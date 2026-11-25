#!/usr/bin/env bash
# Q18 - Gateway API HTTPS termination + HTTP->HTTPS redirect (Envoy Gateway). Host ckne9348.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

install_envoy_gateway
lb_pool gateway-pool 192.168.100.240 192.168.100.250

# --- certificates
mkdir -p /course/18 && cd /course/18
openssl req -x509 -newkey rsa:2048 -nodes -days 365 -subj "/CN=Ebro Internal CA" -keyout ca.key -out ca.crt 2>/dev/null
openssl req -newkey rsa:2048 -nodes -subj "/CN=shop.ebro.internal" -keyout shop.key -out shop.csr 2>/dev/null
printf 'subjectAltName=DNS:shop.ebro.internal\nextendedKeyUsage=serverAuth\n' > shop.ext
openssl x509 -req -in shop.csr -CA ca.crt -CAkey ca.key -CAcreateserial -days 365 -extfile shop.ext -out shop.crt 2>/dev/null
mv ca.key /var/lib/ckne/q18-ca.key; rm -f shop.csr shop.ext ca.srl
cd - >/dev/null

kapply <<YAML
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
---
apiVersion: v1
kind: Namespace
metadata: {name: ebro-gateway}
---
apiVersion: v1
kind: Namespace
metadata: {name: ebro-shop}
---
apiVersion: v1
kind: Namespace
metadata: {name: ebro-import}
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: web, namespace: ebro-gateway}
spec:
  gatewayClassName: eg
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces: {from: All}
---
apiVersion: v1
kind: ConfigMap
metadata: {name: shop-html, namespace: ebro-shop}
data:
  index.html: |
    <html><body><h1>Ebro Shop</h1><p>Fresh oranges from Zaragoza.</p></body></html>
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: shop, namespace: ebro-shop}
spec:
  replicas: 2
  selector: {matchLabels: {app: shop}}
  template:
    metadata: {labels: {app: shop}}
    spec:
      containers:
      - name: shop
        image: $NGINX_IMAGE
        ports: [{containerPort: 80}]
        volumeMounts: [{name: html, mountPath: /usr/share/nginx/html}]
      volumes:
      - name: html
        configMap: {name: shop-html}
---
apiVersion: v1
kind: Service
metadata: {name: shop, namespace: ebro-shop}
spec:
  selector: {app: shop}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: shop, namespace: ebro-shop}
spec:
  parentRefs:
  - name: web
    namespace: ebro-gateway
  hostnames: ["shop.ebro.internal"]
  rules:
  - backendRefs:
    - name: shop
      port: 80
YAML
rollout ebro-shop deploy/shop
retry 60 5 bash -c '[[ -n $(kubectl -n ebro-gateway get gateway web -o jsonpath="{.status.addresses[0].value}") ]]'
GWIP=$(kubectl -n ebro-gateway get gateway web -o jsonpath='{.status.addresses[0].value}')
sed -i '/shop\.ebro\.internal/d' /etc/hosts
echo "$GWIP shop.ebro.internal # ckne-lab" >> /etc/hosts

client() { # ns name user-agent path extra-curl-flags
cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: $2, namespace: $1}
spec:
  replicas: 1
  selector: {matchLabels: {app: $2}}
  template:
    metadata: {labels: {app: $2}}
    spec:
      hostAliases:
      - ip: "$GWIP"
        hostnames: ["shop.ebro.internal"]
      containers:
      - name: $2
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do curl -s -o /dev/null -w '%{http_code} %{url_effective}\\\\n' -m 5 $5 -A '$3' http://shop.ebro.internal$4; sleep ${6:-5}; done"]
YAML
}
{ client ebro-import importer 'ebro-importer/2.4 (+batch)' /api/import/orders '-L -k'
  client ebro-shop uptime-probe 'uptime-probe/1.0' /healthz '' 7; } | kapply
rollout ebro-import deploy/importer
rollout ebro-shop deploy/uptime-probe
retry 30 5 bash -c 'curl -s -m 3 http://shop.ebro.internal | grep -q "Ebro Shop"'
