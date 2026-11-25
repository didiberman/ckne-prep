# Question 9 – Cilium Layer 7 egress policy

- **Host:** `ssh ckne1074`
- **Topics:** Layer 7 Policies · Hubble CLI

> The screenshot of this question did not show the question number; it sits between Q8 and Q10, so it is Q9.

## Scenario (as given)

In *Namespace* `tagus` the *Deployment* `inventory` provides an API on port `8080`. Other *Deployments* like `reporter` and `auditor` call it. The `reporter` should only be able to read stock data. Restrict its outgoing traffic using a *CiliumNetworkPolicy*:

1. It can only call `inventory` using method `GET` on paths starting with `/stock/`, every other request to `inventory` is denied
2. DNS resolution only via the cluster-internal CoreDNS on port `53`
3. No other outgoing traffic is allowed
4. Other *Pods* like `auditor` are not affected

The Hubble CLI is installed and can be used to check the policy verdicts.

> ℹ️ The HTTP `path` in a *CiliumNetworkPolicy* is a regular expression, use one which matches all paths starting with `/stock/`

Test commands:

```bash
k -n tagus exec deploy/reporter -- curl -m 3 inventory:8080/stock/42
k -n tagus exec deploy/reporter -- curl -m 3 -X DELETE inventory:8080/stock/42
k -n tagus exec deploy/reporter -- curl -m 3 inventory:8080/admin
k -n tagus exec deploy/reporter -- curl -m 3 auditor
k -n tagus exec deploy/auditor -- curl -m 3 -X DELETE inventory:8080/stock/42
```

## Answer

Check the pod labels first (the YAML assumes `app=<name>`):

```bash
kubectl -n tagus get pods --show-labels
```

```yaml
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: reporter-egress
  namespace: tagus
spec:
  endpointSelector:
    matchLabels:
      app: reporter
  egress:
  # 1) only GET /stock/... to inventory:8080
  - toEndpoints:
    - matchLabels:
        app: inventory
    toPorts:
    - ports:
      - port: "8080"
        protocol: TCP
      rules:
        http:
        - method: GET
          path: "/stock/.*"
  # 2) DNS only to CoreDNS on port 53
  - toEndpoints:
    - matchLabels:
        io.kubernetes.pod.namespace: kube-system
        k8s-app: kube-dns
    toPorts:
    - ports:
      - port: "53"
        protocol: ANY
```

```bash
kubectl apply -f reporter-egress.yaml
```

Because the policy selects only `reporter` and has only these egress rules, everything else from `reporter` is dropped (point 3), and `auditor` is untouched (point 4).

## Verify

| Command | Expected |
|---|---|
| reporter GET `/stock/42` | works (200 / backend answer) |
| reporter DELETE `/stock/42` | `Access denied` (HTTP 403 from Cilium proxy) |
| reporter GET `/admin` | `Access denied` (403) |
| reporter → `auditor` | timeout (dropped) |
| auditor DELETE `/stock/42` | works |

```bash
cilium hubble port-forward &
hubble observe -n tagus --pod reporter --last 20      # FORWARDED / DROPPED / L7 verdicts
```

## Gotchas

- `path` is a **regex**: `/stock/.*`, not `/stock/*`.
- If an egress rule exists, DNS must be explicitly allowed or `inventory:8080` won't even resolve.
- `method`/`path` rules only work with a `toPorts` block (they trigger the Envoy L7 proxy).
