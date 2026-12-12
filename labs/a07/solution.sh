#!/usr/bin/env bash
# A-07 - Solution: require mutual TLS in namespace payments
# Run on: ckne-taska-07
set -e

# Step 1 - Who is in the mesh? (istio-proxy = sidecar; Istio 1.32 injects it as a native sidecar under initContainers)
kubectl get ns -L istio-injection
kubectl -n payments get pods -o jsonpath="{.items[*].spec.initContainers[*].name}"; echo

# Step 2 - A PeerAuthentication without a selector applies to every workload of its namespace.
#   In istio-system it would be mesh-wide - not wanted here.
mkdir -p /root/exam/task7
cat > /root/exam/task7/require-mtls.yaml <<'YAML'
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: require-mtls
  namespace: payments
spec:
  mtls:
    mode: STRICT
YAML
kubectl apply -f /root/exam/task7/require-mtls.yaml

# Step 3 - Check: 200 from the mesh client, 000 (connection reset) from the plain-text client
sleep 5
kubectl -n checkout exec deploy/checkout -c client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://ledger.payments:8080/
kubectl -n legacy exec deploy/batch-report -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://ledger.payments:8080/ || true
