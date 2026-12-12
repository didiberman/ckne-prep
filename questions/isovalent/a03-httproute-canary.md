# Isovalent Task A-03 – HTTPRoute header-based canary

- **Host:** `ssh ckne-taskA-03`
- **Topics:** HTTPRoute · HTTP routing guide

## Scenario (as given)

In namespace `shop`, the Gateway `shop-gateway` (Envoy Gateway) accepts traffic for host `shop.example.com`. The current version of the shop runs behind the `shop-v1` Service and a new version behind `shop-v2`, both on port `8080`. No route sends traffic to either of them yet.

Create an `HTTPRoute` named `shop-canary` in namespace `shop`, attached to `shop-gateway`, for host `shop.example.com`:

- requests that carry the header `x-canary: true` go to `shop-v2`,
- every other request goes to `shop-v1`.

Write the manifest in the Editor tab in `/root/exam/task3`, then apply it from the node.

**Check your work**

```bash
GW=$(kubectl -n shop get gateway shop-gateway -o jsonpath='{.status.addresses[0].value}')
curl -s -H 'Host: shop.example.com' http://$GW/
curl -s -H 'Host: shop.example.com' -H 'x-canary: true' http://$GW/
```

The first request should return `v1` and the second `v2`.

## Answer

`/root/exam/task3/shop-canary.yaml`:

```yaml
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
```

```bash
kubectl apply -f /root/exam/task3/shop-canary.yaml
```

### Verify

```bash
kubectl -n shop get httproute shop-canary -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status}{"\n"}{end}'
GW=$(kubectl -n shop get gateway shop-gateway -o jsonpath='{.status.addresses[0].value}')
curl -s -H 'Host: shop.example.com' http://$GW/                          # v1
curl -s -H 'Host: shop.example.com' -H 'x-canary: true' http://$GW/      # v2
curl -s -H 'Host: shop.example.com' -H 'x-canary: false' http://$GW/     # v1
```

### Gotchas

- The header match type defaults to `Exact`: `x-canary: false` still goes to v1.
- A rule without `matches` = path prefix `/` = the catch-all. Gateway API picks the most specific match, so rule order does not matter.
- `value: "true"` must be quoted, otherwise YAML makes it a boolean and the API rejects it.
- Without `hostnames` the route would also answer other hosts the listener accepts; here the listener only takes `shop.example.com` anyway.
