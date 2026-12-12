#!/usr/bin/env bash
# A-04 - Solution: send the chat route through the InferencePool
# Run on: ckne-taska-04
set -e

# Step 1 - What is there?
kubectl -n model-serving get httproute chat -o yaml | sed -n '/^spec:/,/^status:/p'
kubectl -n model-serving get inferencepool chat-model -o yaml | sed -n '/^spec:/,/^status:/p'
#   -> the pool selects app=chat-model on port 8000 and names its Endpoint Picker (chat-model-epp)

# Step 2 - Replace the Service backend with the InferencePool (kubectl edit httproute chat works too).
#   Only the backendRef changes: group inference.networking.k8s.io, kind InferencePool, no port
#   (the pool knows its target port). The Gateway then asks the Endpoint Picker which replica to use.
kubectl -n model-serving patch httproute chat --type=json -p '[
  {"op": "replace", "path": "/spec/rules/0/backendRefs", "value": [
    {"group": "inference.networking.k8s.io", "kind": "InferencePool", "name": "chat-model"}
  ]}
]'

# Step 3 - Check: Accepted/ResolvedRefs, then the same replica every time
sleep 5
kubectl -n model-serving get httproute chat -o jsonpath='{range .status.parents[*].conditions[*]}{.type}={.status}{"\n"}{end}'
GW=$(kubectl -n model-serving get gateway llm-gateway -o jsonpath='{.status.addresses[0].value}')
for i in 1 2 3 4 5 6; do
  curl -s -D - -o /dev/null "http://$GW/v1/chat/completions" \
    -H 'Content-Type: application/json' -d @/root/exam/task4/prompt.json | grep -i x-inference-pod
done
