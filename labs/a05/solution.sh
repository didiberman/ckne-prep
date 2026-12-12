#!/usr/bin/env bash
# A-05 - Solution: fix the egress gateway policy
# Run on: ckne-taska-05
set -e
AGENT=$(kubectl -n kube-system get pods -l k8s-app=cilium --field-selector spec.nodeName="$(hostname)" -o name | head -1)

# Step 1 - What does the API see? (it answers with the source IP it got)
kubectl -n billing exec deploy/invoice-sender -- curl -s --max-time 3 http://172.18.250.10:8000 || true

# Step 2 - The policy and what Cilium made of it
kubectl get ciliumegressgatewaypolicy billing-egress -o yaml | sed -n '/^spec:/,$p'
kubectl -n kube-system exec "$AGENT" -c cilium-agent -- cilium-dbg bpf egress list
#   -> the pod is selected and the gateway is this node, but the Egress IP column says 172.18.250.2

# Step 3 - Why: "interface: net0" means "use the FIRST IPv4 address of net0".
ip -4 addr show net0
#   -> 172.18.250.2 is the primary address; the approved 172.18.250.42 is a secondary one.
#   Name the address explicitly with egressIP instead of the interface.
kubectl patch ciliumegressgatewaypolicy billing-egress --type=json -p '[
  {"op": "remove", "path": "/spec/egressGateway/interface"},
  {"op": "add", "path": "/spec/egressGateway/egressIP", "value": "172.18.250.42"}
]'

# Step 4 - Check: map shows 172.18.250.42, the API grants access
sleep 5
kubectl -n kube-system exec "$AGENT" -c cilium-agent -- cilium-dbg bpf egress list
kubectl -n billing exec deploy/invoice-sender -- curl -s --max-time 5 http://172.18.250.10:8000
