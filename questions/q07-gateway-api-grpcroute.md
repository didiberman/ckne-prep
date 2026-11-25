# Question 7 – Gateway API: GRPCRoute

- **Host:** `ssh ckne4619`
- **Topics:** Gateway API · gRPC Routing

## Scenario (as given)

Gateway API *Gateway* `eg` exists in *Namespace* `envoy-gateway`. Its backing *Service* is a LoadBalancer in *Namespace* `envoy-gateway-system`.

A gRPC echo backend *Deployment* `grpc-echo` with *Service* `grpc-echo-svc` runs in *Namespace* `mekong`.

1. Configure the *Gateway*'s HTTP listener `allowedRoutes` to only allow `GRPCRoute` kinds
2. Create a *GRPCRoute* in *Namespace* `mekong` that routes traffic to *Service* `grpc-echo-svc` on port `9000`

You can use `grpcurl` to test the connection via the *Service*'s NodePort:

```bash
grpcurl -plaintext ckne4619:<NodePort> yages.Echo.Ping
```

## Answer

### 1. Restrict the listener to GRPCRoute (and allow other namespaces)

```bash
kubectl -n envoy-gateway get gateway eg -o yaml        # note the HTTP listener's name, e.g. "http"
kubectl -n envoy-gateway edit gateway eg
```

```yaml
spec:
  listeners:
  - name: http                 # keep the existing name/port/protocol
    port: 80
    protocol: HTTP
    allowedRoutes:
      namespaces:
        from: All              # route lives in "mekong", default is "Same" -> would be rejected
      kinds:
      - group: gateway.networking.k8s.io
        kind: GRPCRoute
```

### 2. GRPCRoute in `mekong`

```yaml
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
```

```bash
kubectl apply -f grpcroute.yaml
```

## Verify

```bash
kubectl -n mekong get grpcroute grpc-echo -o yaml | grep -A5 conditions     # Accepted: True, ResolvedRefs: True
kubectl -n envoy-gateway-system get svc                                      # find the NodePort of the gateway Service
grpcurl -plaintext ckne4619:<NodePort> yages.Echo.Ping                       # {"text":"pong"}
```

## Gotchas

- `allowedRoutes.namespaces` defaults to `Same`; the route is in another namespace, so set `from: All` (or a selector), otherwise the route shows `Accepted: False`.
- No ReferenceGrant needed: the backend Service is in the **same** namespace as the route.
