#!/usr/bin/env bash
# A-04: Gateway API + Inference Extension CRDs must exist before the Cilium operator starts.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

retry 5 5 kubectl apply --server-side -f \
  "https://github.com/kubernetes-sigs/gateway-api/releases/download/$GATEWAY_API_CILIUM_VERSION/standard-install.yaml"
# v1.5.0: InferencePool v1 + InferenceObjective (read by the v1.5.0 Endpoint Picker),
# then the version Cilium is built against (adds InferencePoolImport)
for v in "$GIE_VERSION" "$GIE_CRD_VERSION"; do
  retry 5 5 kubectl apply --server-side --force-conflicts -f \
    "https://github.com/kubernetes-sigs/gateway-api-inference-extension/releases/download/$v/manifests.yaml"
done
kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io crd/inferencepools.inference.networking.k8s.io --timeout=120s
