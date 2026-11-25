#!/usr/bin/env bash
# Q1 - Solution: per-Service load balancing algorithm (Maglev)
# Run on: ckne1074
set -e

# Step 1 - Enable the annotation feature in the Helm values file.
#   In Cilium 1.20 the setting is bpf.lbAlgorithmAnnotation. The file already has
#   a "bpf:" block, so add the key INSIDE it (a second "bpf:" key would be invalid):
#
#     bpf:
#       lbAlgorithmAnnotation: true
#       masquerade: true
#
#   (in the exam: vi /course/1/values.yaml)
sed -i 's/^bpf:$/bpf:\n  lbAlgorithmAnnotation: true/' /course/1/values.yaml
grep -A3 '^bpf:' /course/1/values.yaml

# Step 2 - Apply the file to the existing installation
helm upgrade cilium cilium/cilium -n kube-system --version 1.20.3 -f /course/1/values.yaml

# Step 3 - The ConfigMap changed, but the agents only read it on start -> restart them
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium

# Step 4 - Tell the Service to use maglev
kubectl -n rhine annotate svc backend-svc service.cilium.io/lb-algorithm=maglev

# Check: a maglev lookup table now exists for the Service ID of backend-svc
sleep 10
kubectl -n kube-system exec ds/cilium -- cilium-dbg service list | grep -E 'ID|:80/'
kubectl -n kube-system exec ds/cilium -- cilium-dbg bpf lb maglev list | cut -c1-60
