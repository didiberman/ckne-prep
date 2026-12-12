#!/usr/bin/env bash
# Isovalent task A-05 - Fix a CiliumEgressGatewayPolicy. Host ckne-taska-05 (+ ckne-taska-05-worker).
# The policy uses "interface: net0", which makes Cilium SNAT to the FIRST address of net0
# (172.18.250.2), not to the approved 172.18.250.42 -> the API answers 403.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env
source /etc/ckne/env

kubectl label node "$CP_NAME" role=egress --overwrite
kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: billing}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: invoice-sender, namespace: billing}
spec:
  replicas: 1
  selector: {matchLabels: {app: invoice-sender}}
  template:
    metadata: {labels: {app: invoice-sender}}
    spec:
      nodeSelector: {kubernetes.io/hostname: ckne-taska-05-worker}
      containers:
      - name: invoice-sender
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do date; curl -s --max-time 3 http://172.18.250.10:8000; sleep 10; done"]
---
apiVersion: cilium.io/v2
kind: CiliumEgressGatewayPolicy
metadata:
  name: billing-egress
spec:
  selectors:
  - podSelector:
      matchLabels:
        app: invoice-sender
        io.kubernetes.pod.namespace: billing
  destinationCIDRs:
  - 172.18.250.10/32
  egressGateway:
    nodeSelector:
      matchLabels:
        role: egress
    interface: net0
YAML
rollout billing deploy/invoice-sender
# broken on purpose: reaches the API, but from the wrong source IP
retry 20 3 bash -c 'kubectl -n billing exec deploy/invoice-sender -- curl -s --max-time 3 http://172.18.250.10:8000 | grep -q "Access denied"'
baseline sender -n billing deploy/invoice-sender
baseline nodes nodes
ip -4 -o addr show net0 | awk '{print $4}' | sort > /var/lib/ckne/baseline/net0.addrs
