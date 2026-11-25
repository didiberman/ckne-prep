#!/usr/bin/env bash
# Q9 - Solution: Cilium Layer 7 egress policy
# Run on: ckne1074
set -e

# Labels: kubectl -n tagus get pods --show-labels   (app=<name>)
#
# The policy selects only reporter. Once a Pod has egress rules, everything not
# listed is dropped - so DNS must be allowed explicitly, and nothing else is.
# The HTTP path is a regular expression: "/stock/.*"
kubectl apply -f - <<'YAML'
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
  # 1) inventory:8080, only GET /stock/...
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
  # 2) DNS only to CoreDNS
  - toEndpoints:
    - matchLabels:
        io.kubernetes.pod.namespace: kube-system
        k8s-app: kube-dns
    toPorts:
    - ports:
      - port: "53"
        protocol: ANY
YAML

# Test (expected: 200, 403, 403, timeout, 200)
sleep 10
kubectl -n tagus exec deploy/reporter -- curl -s -o /dev/null -w '%{http_code}\n' -m 3 inventory:8080/stock/42
kubectl -n tagus exec deploy/reporter -- curl -s -o /dev/null -w '%{http_code}\n' -m 3 -X DELETE inventory:8080/stock/42
kubectl -n tagus exec deploy/reporter -- curl -s -o /dev/null -w '%{http_code}\n' -m 3 inventory:8080/admin
kubectl -n tagus exec deploy/reporter -- curl -s -o /dev/null -w '%{http_code}\n' -m 3 auditor || true
kubectl -n tagus exec deploy/auditor  -- curl -s -o /dev/null -w '%{http_code}\n' -m 3 -X DELETE inventory:8080/stock/42
