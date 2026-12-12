#!/usr/bin/env bash
# A-06 - Solution: only app=client may reach server
# Run on: ckne-taska-06
set -e

# Step 1 - Check the labels first
kubectl get pods --show-labels

# Step 2 - One NetworkPolicy on the server Pods. Selecting them with an Ingress policy
#   switches them to "deny by default"; the single "from" entry is the only exception.
#   podSelector alone (no namespaceSelector) = Pods in the same namespace with that label.
mkdir -p /root/exam/task6
cat > /root/exam/task6/server-allow-client.yaml <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: server-allow-client
  namespace: default
spec:
  podSelector:
    matchLabels:
      app: server
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: client
YAML
kubectl apply -f /root/exam/task6/server-allow-client.yaml

# Step 3 - Check: 200, then two timeouts (000)
sleep 3
kubectl exec deploy/client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://server
kubectl exec deploy/other-client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://server || true
kubectl exec unlabeled -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://server || true
