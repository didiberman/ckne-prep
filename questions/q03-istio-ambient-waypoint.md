# Question 3 – Istio ambient mesh, waypoint and AuthorizationPolicy

- **Host:** `ssh ckne9348`
- **Topics:** Configure waypoint proxies · Authorization Policy

> The screenshot of this question did not show the question number; it sits between Q2 and Q4, so it is Q3.

## Scenario (as given)

Istio is installed in ambient mode. In *Namespace* `seine` the *Deployment* `ledger` provides an API on port `8080`, which is called by *Deployments* `billing` and `analytics`. Each of them runs with its own *ServiceAccount*. A waypoint `waypoint` already exists in the *Namespace* but isn't used yet:

1. Add *Namespace* `seine` to the ambient mesh
2. Traffic to *Service* `ledger` should go through the waypoint
3. Create *AuthorizationPolicy* `ledger` which allows:
   - *ServiceAccount* `billing` to use any method on paths starting with `/payments/`
   - *ServiceAccount* `analytics` to only use method `GET`

   Every other request to `ledger` should be denied

These commands can be used to test the connections:

```bash
k -n seine exec deploy/billing -- curl -s -m 3 -X POST ledger:8080/payments/7
k -n seine exec deploy/billing -- curl -s -m 3 -X DELETE ledger:8080/admin
k -n seine exec deploy/analytics -- curl -s -m 3 ledger:8080/reports
k -n seine exec deploy/analytics -- curl -s -m 3 -X POST ledger:8080/reports
```

## Answer

### 1. Add the namespace to ambient

```bash
kubectl label namespace seine istio.io/dataplane-mode=ambient
```

### 2. Route the Service through the waypoint

```bash
kubectl -n seine label service ledger istio.io/use-waypoint=waypoint
```

(Check the waypoint is ready: `kubectl -n seine get gateway waypoint` → `PROGRAMMED True`.)

### 3. AuthorizationPolicy attached to the Service (L7 → enforced at the waypoint)

```yaml
apiVersion: security.istio.io/v1
kind: AuthorizationPolicy
metadata:
  name: ledger
  namespace: seine
spec:
  targetRefs:
  - group: ""
    kind: Service
    name: ledger
  action: ALLOW
  rules:
  - from:
    - source:
        principals: ["cluster.local/ns/seine/sa/billing"]
    to:
    - operation:
        paths: ["/payments/*"]
  - from:
    - source:
        principals: ["cluster.local/ns/seine/sa/analytics"]
    to:
    - operation:
        methods: ["GET"]
```

```bash
kubectl apply -f ledger-authz.yaml
```

An `ALLOW` policy with rules means **everything not matched is denied**, which satisfies "every other request denied".

## Verify

| Command | Expected |
|---|---|
| billing POST `/payments/7` | allowed |
| billing DELETE `/admin` | `RBAC: access denied` (403) |
| analytics GET `/reports` | allowed |
| analytics POST `/reports` | `RBAC: access denied` (403) |

## Gotchas

- L7 fields (`methods`, `paths`) only work when the policy is enforced **at a waypoint** → use `targetRefs` (Service or Gateway), **not** `selector`.
- Without the `istio.io/use-waypoint` label on the Service, traffic bypasses the waypoint and L7 rules are ignored/rejected.
- Principal format: `<trust-domain>/ns/<namespace>/sa/<serviceaccount>`.
