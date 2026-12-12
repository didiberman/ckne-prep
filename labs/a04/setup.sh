#!/usr/bin/env bash
# Isovalent task A-04 - Route through an InferencePool. Host ckne-taska-04.
# Cilium 1.21 Gateway (gatewayAPI.inferenceExtension.enabled), 3 simulated vLLM replicas
# (llm-d-inference-sim, returns x-inference-pod), InferencePool + Endpoint Picker from the GIE chart.
# The HTTPRoute "chat" points at the plain Service -> random replica per request.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

lb_pool gateway-pool 192.168.100.240 192.168.100.250
GIE_EPP_IMAGE=registry.k8s.io/gateway-api-inference-extension/epp:$GIE_VERSION
prepull "$LLM_D_SIM_IMAGE" "$GIE_EPP_IMAGE"
mkdir -p /root/exam/task4
cp files/prompt.json /root/exam/task4/prompt.json

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: model-serving}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: chat-model, namespace: model-serving}
spec:
  replicas: 3
  selector: {matchLabels: {app: chat-model}}
  template:
    metadata: {labels: {app: chat-model}}
    spec:
      containers:
      - name: vllm
        image: $LLM_D_SIM_IMAGE
        args: ["--model", "meta-llama/Llama-3.1-8B-Instruct", "--port", "8000", "--mode", "random"]
        env:
        - name: POD_NAME
          valueFrom: {fieldRef: {fieldPath: metadata.name}}
        - name: NAMESPACE
          valueFrom: {fieldRef: {fieldPath: metadata.namespace}}
        ports: [{containerPort: 8000, name: http}]
        resources: {requests: {cpu: 10m, memory: 32Mi}}
---
apiVersion: v1
kind: Service
metadata: {name: chat-model, namespace: model-serving}
spec:
  selector: {app: chat-model}
  ports: [{name: http, port: 8000, targetPort: http}]
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: llm-gateway, namespace: model-serving}
spec:
  gatewayClassName: cilium
  listeners:
  - name: http
    protocol: HTTP
    port: 80
---
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: chat, namespace: model-serving}
spec:
  parentRefs:
  - name: llm-gateway
  rules:
  - matches:
    - path: {type: PathPrefix, value: /v1}
    backendRefs:
    - name: chat-model
      port: 8000
YAML
# InferencePool "chat-model" + its Endpoint Picker (Deployment/Service chat-model-epp)
retry 5 10 helm upgrade --install chat-model oci://registry.k8s.io/gateway-api-inference-extension/charts/inferencepool \
  --version "$GIE_VERSION" -n model-serving \
  --set inferencePool.modelServers.matchLabels.app=chat-model \
  --set experimentalHttpRoute.enabled=false \
  --set inferenceExtension.resources.requests.cpu=100m \
  --set inferenceExtension.resources.requests.memory=256Mi \
  --set inferenceExtension.resources.limits.memory=1Gi \
  --timeout 5m
rollout model-serving deploy/chat-model 900s
rollout model-serving deploy/chat-model-epp 900s
retry 60 5 bash -c '[[ $(kubectl -n model-serving get gateway llm-gateway -o jsonpath="{.status.conditions[?(@.type==\"Programmed\")].status}") == True ]]'
GW=$(kubectl -n model-serving get gateway llm-gateway -o jsonpath='{.status.addresses[0].value}')
retry 30 5 bash -c "curl -sf -m 10 http://$GW/v1/chat/completions -H 'Content-Type: application/json' -d @/root/exam/task4/prompt.json >/dev/null"
baseline route -n model-serving httproute/chat
baseline serving -n model-serving deploy/chat-model deploy/chat-model-epp inferencepool/chat-model
