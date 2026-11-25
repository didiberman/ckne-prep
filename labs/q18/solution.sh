#!/usr/bin/env bash
# Q18 - Solution: HTTPS termination and HTTP->HTTPS redirect
# Run on: ckne9348
set -e

# Step 1 - TLS Secret from the cert files
kubectl -n ebro-shop create secret tls shop-tls \
  --cert=/course/18/shop.crt --key=/course/18/shop.key

# Step 2 - Add the https listener to the Gateway (it references a Secret in ebro-shop)
#   (in the exam: kubectl -n ebro-gateway edit gateway web)
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: web
  namespace: ebro-gateway
spec:
  gatewayClassName: eg
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All
  - name: https
    protocol: HTTPS
    port: 443
    hostname: shop.ebro.internal
    tls:
      mode: Terminate
      certificateRefs:
      - kind: Secret
        name: shop-tls
        namespace: ebro-shop
    allowedRoutes:
      namespaces:
        from: All
YAML

# Cross-namespace reference -> ReferenceGrant in the namespace of the Secret
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-gateway-to-shop-tls
  namespace: ebro-shop
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: Gateway
    namespace: ebro-gateway
  to:
  - group: ""
    kind: Secret
    name: shop-tls
YAML

# Step 3 - Route "shop" only on the https listener (sectionName) ...
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop
  namespace: ebro-shop
spec:
  parentRefs:
  - name: web
    namespace: ebro-gateway
    sectionName: https
  hostnames:
  - shop.ebro.internal
  rules:
  - backendRefs:
    - name: shop
      port: 80
YAML

# ... and a redirect route on the http listener
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop-redirect
  namespace: ebro-shop
spec:
  parentRefs:
  - name: web
    namespace: ebro-gateway
    sectionName: http
  hostnames:
  - shop.ebro.internal
  rules:
  - filters:
    - type: RequestRedirect
      requestRedirect:
        scheme: https
        statusCode: 301
YAML

sleep 15
curl -I http://shop.ebro.internal                                   # 301
curl -L --cacert /course/18/ca.crt http://shop.ebro.internal        # shop page

# Step 4 - The importer's redirected requests in the Envoy access log.
#   The Envoy proxy Pod of Gateway "web" runs in envoy-gateway-system.
#   Keep only lines from the importer (its user agent) with status 301.
sleep 30
kubectl -n envoy-gateway-system get pods
ENVOY=$(kubectl -n envoy-gateway-system get pods -l gateway.envoyproxy.io/owning-gateway-name=web -o name)
kubectl -n envoy-gateway-system logs "$ENVOY" -c envoy --since=60s \
  | grep 'ebro-importer' | grep -w 301 > /course/18/access.log
head -3 /course/18/access.log
