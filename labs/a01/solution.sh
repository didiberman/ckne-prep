#!/usr/bin/env bash
# A-01 - Solution: install Cilium 1.20.4 with cluster-pool IPAM
# Run on: ckne1-control-plane
set -e

# Step 1 - Starting point: no CNI -> NotReady nodes, Pending Pods
kubectl get nodes
ls /etc/cni/net.d/ || true

# Step 2 - Install with Helm. cluster-pool IPAM: the operator hands each node a /24 out of
#   clusterPoolIPv4PodCIDRList (instead of using the Kubernetes node podCIDR).
#   kube-proxy is running here, so no kube-proxy replacement settings are needed.
helm repo add cilium https://helm.cilium.io/ >/dev/null 2>&1 || true
helm repo update cilium >/dev/null
helm install cilium cilium/cilium --version 1.20.4 \
  --namespace kube-system \
  --set ipam.mode=cluster-pool \
  --set ipam.operator.clusterPoolIPv4PodCIDRList=10.200.0.0/16 \
  --set ipam.operator.clusterPoolIPv4MaskSize=24
#   (same with the CLI: cilium install --version 1.20.4 --set ipam.mode=cluster-pool ...)

# Step 3 - Wait for Cilium, then for the nodes and the Pods
cilium status --wait
kubectl wait node --all --for=condition=Ready --timeout=300s
kubectl wait pod -l 'app in (echo,probe)' --for=condition=Ready --timeout=300s

# Step 4 - Check
kubectl get ciliumnodes -o custom-columns=NODE:.metadata.name,PODCIDRS:.spec.ipam.podCIDRs
kubectl get pods -o wide
kubectl exec deploy/probe -- curl -s --max-time 5 http://echo:8080
