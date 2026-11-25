# Question 18 – Gateway API: HTTPS termination and HTTP→HTTPS redirect

- **Host:** `ssh ckne9348`
- **Topics:** TLS Configuration · HTTP Redirects and Rewrites

## Scenario (as given)

*Gateway* `web` in *Namespace* `ebro-gateway` exposes *Deployment* `shop` in *Namespace* `ebro-shop` for hostname `shop.ebro.internal` via *HTTPRoute* `shop`. Implement HTTPS termination:

1. Create TLS *Secret* `shop-tls` in *Namespace* `ebro-shop` from cert files `/course/18/shop.crt` and `/course/18/shop.key`
2. Add listener `https` on port `443` to the *Gateway* which terminates TLS using that *Secret*. Create the required *ReferenceGrant* in *Namespace* `ebro-shop`
3. *HTTPRoute* `shop` should only be served on the `https` listener. Create *HTTPRoute* `shop-redirect` in *Namespace* `ebro-shop` which redirects requests on the `http` listener to HTTPS with status `301`
4. *Deployment* `importer` in *Namespace* `ebro-import` still calls the shop using HTTP. Find its redirected requests in the access logs of the Envoy proxy of the *Gateway* and write only these log entries into `/course/18/access.log`

> ℹ️ Hostname `shop.ebro.internal` resolves to the *Gateway*'s LoadBalancer IP on the node. Test with `curl -L --cacert /course/18/ca.crt http://shop.ebro.internal`

## Answer

### 1. TLS Secret

```bash
kubectl -n ebro-shop create secret tls shop-tls \
  --cert=/course/18/shop.crt --key=/course/18/shop.key
```

### 2. HTTPS listener + ReferenceGrant

The Gateway (namespace `ebro-gateway`) references a Secret in another namespace (`ebro-shop`) → needs a ReferenceGrant **in the Secret's namespace**.

```bash
kubectl -n ebro-gateway get gateway web -o yaml        # see existing http listener
kubectl -n ebro-gateway edit gateway web
```

Add to `spec.listeners`:

```yaml
  - name: https
    port: 443
    protocol: HTTPS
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
```

```yaml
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
```

### 3. Route only on https + redirect route for http

Edit the existing route's parentRef so it only attaches to the `https` listener:

```bash
kubectl -n ebro-shop edit httproute shop
```

```yaml
spec:
  parentRefs:
  - name: web
    namespace: ebro-gateway
    sectionName: https
```

Create the redirect route:

```yaml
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
```

Test:

```bash
curl -L --cacert /course/18/ca.crt http://shop.ebro.internal      # 301 -> https -> shop content
curl -I http://shop.ebro.internal                                 # HTTP/1.1 301
```

### 4. Extract the importer's redirected requests from Envoy's access log

The Gateway's Envoy proxy Pod runs in the controller namespace (for Envoy Gateway: `envoy-gateway-system`).

```bash
kubectl get pods -A | grep -i envoy                                  # find the proxy pod of Gateway "web"
kubectl -n ebro-import get pods -o wide                              # importer pod IP
kubectl -n envoy-gateway-system logs <envoy-proxy-pod> -c envoy | tail   # inspect the log format
```

Keep only the importer's 301 entries (match its Pod IP and/or user agent, whatever identifies it in the log format):

```bash
kubectl -n envoy-gateway-system logs <envoy-proxy-pod> -c envoy \
  | grep ' 301 ' | grep '<IMPORTER_POD_IP_or_USER_AGENT>' > /course/18/access.log
```

## Verify

```bash
kubectl -n ebro-gateway get gateway web                              # PROGRAMMED True, https listener ResolvedRefs True
kubectl -n ebro-shop get httproute                                   # both Accepted
cat /course/18/access.log                                            # only importer's 301 lines
```

## Gotchas

- ReferenceGrant goes into the **target** namespace (`ebro-shop`), `from` = Gateway in `ebro-gateway`.
- `sectionName` is what pins a route to a listener; `shop` → `https`, `shop-redirect` → `http`.
- The `access.log` must contain **only** the importer's redirected requests, not curl tests of your own.
- *(Envoy proxy pod namespace/name depends on the Gateway implementation in the lab – find it with `kubectl get pods -A`.)*
