#!/usr/bin/env bash
# Q8 - Cilium Egress Gateway. Host ckne2705 (secondary IP 192.168.100.155 on enp0s8).
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/8
cp files/egress-policy.yaml /course/8/egress-policy.yaml
ip -4 addr show enp0s8 | grep -q '192.168.100.155/' || { log "secondary IP missing on enp0s8"; exit 1; }

workload() { # ns name label
  cat <<YAML
---
apiVersion: v1
kind: Namespace
metadata: {name: $1}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: $2, namespace: $1}
spec:
  replicas: ${4:-1}
  selector: {matchLabels: {app: $3}}
  template:
    metadata: {labels: {app: $3}}
    spec:
      containers:
      - name: $2
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do curl -s -m 3 -o /dev/null -w '%{http_code}\\\\n' http://1.1.1.1; sleep 5; done"]
YAML
}
{ workload snake exiter exiter 2; workload snake stayer stayer; workload lizard exiter exiter; } | kapply
pods_ready snake
pods_ready lizard
