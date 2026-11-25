#!/usr/bin/env bash
# Q12 - Solution: Gateway API Inference Extension
# Run on: ckne4619
set -e

# Step 1 - HTTPRoute whose backend is the InferencePool (not a Service!)
kubectl apply -f - <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: llm-route
  namespace: elbe
spec:
  parentRefs:
  - name: inference-gateway
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - group: inference.networking.k8s.io
      kind: InferencePool
      name: vllm-sim
YAML

# Step 2 - Fill in /course/12/inferenceobjective.yaml. Filled in it looks like this:
cat > /course/12/inferenceobjective.yaml <<'YAML'
apiVersion: inference.networking.x-k8s.io/v1alpha2
kind: InferenceObjective
metadata:
  name: chat-high
  namespace: elbe
spec:
  priority: 10
  poolRef:
    group: inference.networking.k8s.io
    name: vllm-sim
YAML
kubectl apply -f /course/12/inferenceobjective.yaml

# Check the route: Accepted + ResolvedRefs should be True
sleep 10
kubectl -n elbe get httproute llm-route -o jsonpath='{.status.parents[0].conditions[*].type}{"\n"}{.status.parents[0].conditions[*].status}{"\n"}'

# Step 3 - Send the request and save the response
curl -X POST -H "Content-Type: application/json" -d @/course/12/payload.json \
  ckne4619:30012/v1/completions -o /course/12/completion.json
cat /course/12/completion.json
