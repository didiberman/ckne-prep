#!/usr/bin/env bash
# Isovalent task A-09 - Find the failing call with tracing. Host ckne-taska-09.
# shopper -> web-ui -> cart -> pricing (v1 80% / v2 20%), Istio sidecars, every request traced to Jaeger.
# Fault: the DestinationRule's v2 subset also requires release=canary, which no Pod has ->
# the 20% sent to v2 get "503 no healthy upstream" (Envoy response flag UH) on cart -> pricing.
# Jaeger UI: NodePort 30009 (http://<node-ip>:30009/jaeger/ from your laptop).
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

install_istioctl
retry 3 30 istioctl install -y --set profile=minimal \
  --set meshConfig.enableTracing=true \
  --set 'meshConfig.extensionProviders[0].name=jaeger' \
  --set 'meshConfig.extensionProviders[0].opentelemetry.service=jaeger-collector.istio-system.svc.cluster.local' \
  --set 'meshConfig.extensionProviders[0].opentelemetry.port=4317'
rollout istio-system deploy/istiod
retry 5 5 kubectl apply -f "https://raw.githubusercontent.com/istio/istio/release-${ISTIO_VERSION%.*}/samples/addons/jaeger.yaml"
rollout istio-system deploy/jaeger
set_nodeport() {
  kubectl -n istio-system patch svc tracing --type=json -p '[
    {"op":"replace","path":"/spec/type","value":"NodePort"},
    {"op":"add","path":"/spec/ports/0/nodePort","value":30009}]'
}
retry 5 5 set_nodeport

svc() { # name
  cat <<YAML
---
apiVersion: v1
kind: Service
metadata: {name: $1, namespace: retail, labels: {app: $1}}
spec:
  selector: {app: $1}
  ports: [{name: http, port: 8080, targetPort: 8080}]
YAML
}
app() { # deployment app-label version NAME UPSTREAM
  cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: $1, namespace: retail}
spec:
  replicas: 1
  selector: {matchLabels: {app: $2, version: $3}}
  template:
    metadata: {labels: {app: $2, version: $3}}
    spec:
      containers:
      - name: app
        image: $PYTHON_IMAGE
        command: ["python3", "-u", "/app/app.py"]
        env: [{name: NAME, value: "$4"}, {name: UPSTREAM, value: "$5"}]
        ports: [{name: http, containerPort: 8080}]
        readinessProbe: {tcpSocket: {port: 8080}, periodSeconds: 5}
        volumeMounts: [{name: app, mountPath: /app}]
      volumes: [{name: app, configMap: {name: retail-app}}]
YAML
}
kubectl create namespace retail --dry-run=client -o yaml | kubectl apply -f -
kubectl label namespace retail istio-injection=enabled --overwrite
kubectl -n retail create configmap retail-app --from-file=app.py=files/app.py --dry-run=client -o yaml | kubectl apply -f -
{
  cat <<YAML
apiVersion: telemetry.istio.io/v1
kind: Telemetry
metadata: {name: mesh-default, namespace: istio-system}
spec:
  tracing:
  - providers: [{name: jaeger}]
    randomSamplingPercentage: 100
YAML
  app web-ui web-ui v1 web-ui http://cart:8080/
  app cart cart v1 cart http://pricing:8080/
  app pricing-v1 pricing v1 pricing-v1 ""
  app pricing-v2 pricing v2 pricing-v2 ""
  svc web-ui; svc cart; svc pricing
  cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: shopper, namespace: retail}
spec:
  replicas: 1
  selector: {matchLabels: {app: shopper}}
  template:
    metadata: {labels: {app: shopper}}
    spec:
      containers:
      - name: client
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do curl -s -o /dev/null --max-time 3 http://web-ui:8080/; sleep 1; done"]
---
apiVersion: networking.istio.io/v1
kind: DestinationRule
metadata: {name: pricing, namespace: retail}
spec:
  host: pricing
  subsets:
  - name: v1
    labels: {version: v1}
  - name: v2
    labels: {version: v2, release: canary}
---
apiVersion: networking.istio.io/v1
kind: VirtualService
metadata: {name: pricing, namespace: retail}
spec:
  hosts: [pricing]
  http:
  - route:
    - destination: {host: pricing, subset: v1}
      weight: 80
    - destination: {host: pricing, subset: v2}
      weight: 20
YAML
} | kapply
for d in web-ui cart pricing-v1 pricing-v2 shopper; do rollout retail "deploy/$d"; done
kubectl -n retail get pods -o jsonpath='{.items[*].spec.initContainers[*].name} {.items[*].spec.containers[*].name}' | grep -qw istio-proxy || { log "no sidecars in retail"; exit 1; }
baseline retail -n retail deploy/web-ui deploy/cart deploy/pricing-v1 deploy/pricing-v2 deploy/shopper
