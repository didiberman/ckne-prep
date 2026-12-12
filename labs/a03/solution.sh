#!/usr/bin/env bash
# A-03 - Solution: header-based canary with an HTTPRoute
# Run on: ckne-taska-03
set -e

# Step 1 - Look at the Gateway: listener port, hostname, which namespaces may attach
kubectl -n shop get gateway shop-gateway -o yaml | sed -n '/^spec:/,/^status:/p'
kubectl -n shop get svc

# Step 2 - Rules are evaluated most specific first, so the order in the file does not matter:
#   rule 1 matches requests with header x-canary: true  -> shop-v2
#   rule 2 has no match (= path prefix /)               -> shop-v1
mkdir -p /root/exam/task3
cat > /root/exam/task3/shop-canary.yaml <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop-canary
  namespace: shop
spec:
  parentRefs:
  - name: shop-gateway
  hostnames:
  - shop.example.com
  rules:
  - matches:
    - headers:
      - name: x-canary
        value: "true"
    backendRefs:
    - name: shop-v2
      port: 8080
  - backendRefs:
    - name: shop-v1
      port: 8080
YAML
kubectl apply -f /root/exam/task3/shop-canary.yaml

# Step 3 - Check: v1, then v2
sleep 5
GW=$(kubectl -n shop get gateway shop-gateway -o jsonpath='{.status.addresses[0].value}')
curl -s -H 'Host: shop.example.com' "http://$GW/"
curl -s -H 'Host: shop.example.com' -H 'x-canary: true' "http://$GW/"
