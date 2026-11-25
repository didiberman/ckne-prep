#!/usr/bin/env bash
# Q12 - Gateway API Inference Extension (Istio as inference gateway). Host ckne4619.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/12
cp files/inferenceobjective.yaml files/payload.json /course/12/

install_gateway_api_crds
retry 5 5 kubectl apply --server-side -f \
  "https://github.com/kubernetes-sigs/gateway-api-inference-extension/releases/download/$GIE_VERSION/manifests.yaml"
kubectl wait --for=condition=Established crd/inferencepools.inference.networking.k8s.io crd/inferenceobjectives.inference.networking.x-k8s.io --timeout=120s
install_istioctl
retry 3 30 istioctl install -y --set profile=minimal \
  --set values.pilot.env.ENABLE_GATEWAY_API_INFERENCE_EXTENSION=true
rollout istio-system deploy/istiod

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: elbe}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: vllm-sim, namespace: elbe}
spec:
  replicas: 3
  selector: {matchLabels: {app: vllm-sim}}
  template:
    metadata:
      labels:
        app: vllm-sim
        inference.networking.k8s.io/engine-type: vllm
    spec:
      containers:
      - name: vllm-sim
        image: ghcr.io/llm-d/llm-d-inference-sim:v0.8.2
        args: ["--model", "meta-llama/Llama-3.1-8B-Instruct", "--port", "8000", "--mode", "random"]
        env:
        - name: POD_NAME
          valueFrom: {fieldRef: {fieldPath: metadata.name}}
        - name: NAMESPACE
          valueFrom: {fieldRef: {fieldPath: metadata.namespace}}
        ports: [{containerPort: 8000, name: http}]
        resources: {requests: {cpu: 10m, memory: 32Mi}}
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata:
  name: inference-gateway
  namespace: elbe
  annotations:
    networking.istio.io/service-type: NodePort
spec:
  gatewayClassName: istio
  listeners:
  - name: http
    port: 80
    protocol: HTTP
YAML
retry 5 10 helm upgrade --install vllm-sim oci://registry.k8s.io/gateway-api-inference-extension/charts/inferencepool \
  --version "$GIE_VERSION" -n elbe \
  --set inferencePool.modelServers.matchLabels.app=vllm-sim \
  --set provider.name=istio \
  --set experimentalHttpRoute.enabled=false \
  --set inferenceExtension.resources.requests.cpu=100m \
  --set inferenceExtension.resources.requests.memory=256Mi \
  --set inferenceExtension.resources.limits.memory=1Gi \
  --wait --timeout 10m
rollout elbe deploy/vllm-sim
rollout elbe deploy/vllm-sim-epp
retry 60 5 kubectl -n elbe get svc inference-gateway-istio
# expose the gateway on the fixed NodePort used in the question
set_nodeport() {
  local i
  i=$(kubectl -n elbe get svc inference-gateway-istio -o json | jq '[.spec.ports[].port] | index(80)')
  kubectl -n elbe patch svc inference-gateway-istio --type=json \
    -p "[{\"op\":\"replace\",\"path\":\"/spec/ports/$i/nodePort\",\"value\":30012}]"
}
retry 10 5 set_nodeport
sleep 10   # make sure istiod does not reconcile it away
kubectl -n elbe get svc inference-gateway-istio -o jsonpath='{.spec.ports[?(@.port==80)].nodePort}' | grep -qx 30012
retry 60 5 bash -c '[[ $(kubectl -n elbe get gateway inference-gateway -o jsonpath="{.status.conditions[?(@.type==\"Programmed\")].status}") == True ]]'
