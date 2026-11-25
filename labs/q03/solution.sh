#!/usr/bin/env bash
# Q3 - Solution: Istio ambient, waypoint and AuthorizationPolicy
# Run on: ckne9348
set -e

# Step 1 - Add the namespace to the ambient mesh
kubectl label namespace seine istio.io/dataplane-mode=ambient

# Step 2 - Send traffic for Service ledger through the waypoint
kubectl -n seine label service ledger istio.io/use-waypoint=waypoint

# Step 3 - AuthorizationPolicy for ledger.
#   L7 rules (paths/methods) are enforced by the waypoint, so the policy is attached
#   to the Service with targetRefs (NOT a pod selector).
#   An ALLOW policy denies everything it does not match.
kubectl apply -f - <<'YAML'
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
  - from:                       # billing: any method on /payments/...
    - source:
        principals: ["cluster.local/ns/seine/sa/billing"]
    to:
    - operation:
        paths: ["/payments/*"]
  - from:                       # analytics: only GET
    - source:
        principals: ["cluster.local/ns/seine/sa/analytics"]
    to:
    - operation:
        methods: ["GET"]
YAML

# Test (expected: 200, 403, 200, 403)
sleep 15
kubectl -n seine exec deploy/billing   -- curl -s -o /dev/null -w '%{http_code}\n' -X POST   ledger:8080/payments/7
kubectl -n seine exec deploy/billing   -- curl -s -o /dev/null -w '%{http_code}\n' -X DELETE ledger:8080/admin
kubectl -n seine exec deploy/analytics -- curl -s -o /dev/null -w '%{http_code}\n'           ledger:8080/reports
kubectl -n seine exec deploy/analytics -- curl -s -o /dev/null -w '%{http_code}\n' -X POST   ledger:8080/reports
