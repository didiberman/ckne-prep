#!/usr/bin/env bash
# Q7 - Gateway API GRPCRoute (Envoy Gateway). Host ckne4619.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

install_envoy_gateway
install_grpcurl

# The classic yages image only exists as a Docker schema-1 manifest, which containerd 2.x
# refuses to pull. Convert it once with skopeo and import it into containerd.
retry 5 10 apt-get install -yq skopeo
retry 5 10 skopeo copy -q docker://quay.io/mhausenblas/yages:0.1.0 \
  docker-archive:/tmp/yages.tar:quay.io/mhausenblas/yages:0.1.0
ctr -n k8s.io images import /tmp/yages.tar
rm -f /tmp/yages.tar
lb_pool gateway-pool 192.168.100.240 192.168.100.250

kapply <<YAML
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
---
apiVersion: v1
kind: Namespace
metadata: {name: envoy-gateway}
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: eg, namespace: envoy-gateway}
spec:
  gatewayClassName: eg
  listeners:
  - name: http
    protocol: HTTP
    port: 80
---
apiVersion: v1
kind: Namespace
metadata: {name: mekong}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: grpc-echo, namespace: mekong}
spec:
  replicas: 1
  selector: {matchLabels: {app: grpc-echo}}
  template:
    metadata: {labels: {app: grpc-echo}}
    spec:
      containers:
      - name: grpc-echo
        image: quay.io/mhausenblas/yages:0.1.0
        imagePullPolicy: IfNotPresent   # pre-imported (schema-1 image, see above)
        ports: [{containerPort: 9000, name: grpc}]
---
apiVersion: v1
kind: Service
metadata: {name: grpc-echo-svc, namespace: mekong}
spec:
  selector: {app: grpc-echo}
  ports: [{name: grpc, port: 9000, targetPort: 9000}]
YAML
rollout mekong deploy/grpc-echo
retry 60 5 bash -c '[[ $(kubectl -n envoy-gateway get gateway eg -o jsonpath="{.status.conditions[?(@.type==\"Programmed\")].status}") == True ]]'
retry 30 5 bash -c 'kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=eg -o name | grep -q .'
