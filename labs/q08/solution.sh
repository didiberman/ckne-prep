#!/usr/bin/env bash
# Q8 - Solution: Cilium Egress Gateway
# Run on: ckne2705
set -e

# Step 1 - Enable the feature in cilium-config
#   (in the exam: kubectl -n kube-system edit cm cilium-config
#    and add:  enable-ipv4-egress-gateway: "true")
kubectl -n kube-system patch cm cilium-config --type=merge \
  -p '{"data":{"enable-ipv4-egress-gateway":"true"}}'

# The ConfigMap is only read at start -> restart operator and agents
kubectl -n kube-system rollout restart deploy/cilium-operator
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status deploy/cilium-operator
kubectl -n kube-system rollout status ds/cilium

# Step 2 - Fill in the template /course/8/egress-policy.yaml. Filled in it looks like this:
#   - io.kubernetes.pod.namespace limits the selector to namespace snake
#   - the master node is selected via its control-plane label
cat > /course/8/egress-policy.yaml <<'YAML'
apiVersion: cilium.io/v2
kind: CiliumEgressGatewayPolicy
metadata:
  name: snake-egress
spec:
  selectors:
  - podSelector:
      matchLabels:
        app: exiter
        io.kubernetes.pod.namespace: snake
  destinationCIDRs:
  - "0.0.0.0/0"
  excludedCIDRs:
  - "10.244.0.0/16"
  - "10.96.0.0/12"
  egressGateway:
    nodeSelector:
      matchLabels:
        node-role.kubernetes.io/control-plane: ""
    egressIP: 192.168.100.155
YAML
kubectl apply -f /course/8/egress-policy.yaml

# Check: one entry per exiter Pod IP -> 0.0.0.0/0 with egress IP 192.168.100.155
sleep 15
kubectl -n snake get pods -o wide
kubectl -n kube-system exec ds/cilium -- cilium-dbg bpf egress list
