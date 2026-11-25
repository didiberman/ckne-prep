#!/usr/bin/env bash
# Q7 - Solution: Gateway API GRPCRoute
# Run on: ckne4619
set -e

# Step 1 - Restrict the HTTP listener to GRPCRoute.
#   The route lives in namespace mekong, but allowedRoutes defaults to "Same"
#   namespace -> also allow routes from other namespaces.
#   (in the exam: kubectl -n envoy-gateway edit gateway eg)
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: eg
  namespace: envoy-gateway
spec:
  gatewayClassName: eg
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    allowedRoutes:
      namespaces:
        from: All
      kinds:
      - group: gateway.networking.k8s.io
        kind: GRPCRoute
YAML

# Step 2 - GRPCRoute to grpc-echo-svc:9000 (same namespace -> no ReferenceGrant needed)
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: GRPCRoute
metadata:
  name: grpc-echo
  namespace: mekong
spec:
  parentRefs:
  - name: eg
    namespace: envoy-gateway
  rules:
  - backendRefs:
    - name: grpc-echo-svc
      port: 9000
YAML

# Test through the NodePort of the gateway's Service
sleep 15
kubectl -n envoy-gateway-system get svc      # PORT(S) 80:<NodePort>
NODEPORT=$(kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=eg \
  -o jsonpath='{.items[0].spec.ports[0].nodePort}')
grpcurl -plaintext ckne4619:$NODEPORT yages.Echo.Ping      # {"text": "pong"}
