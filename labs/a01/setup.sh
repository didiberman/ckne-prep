#!/usr/bin/env bash
# Isovalent task A-01 - Install Cilium. Nodes ckne1-control-plane + ckne1-worker, no CNI yet
# (lab.env: CNI=none, kube-proxy is installed). Both nodes are NotReady, the Pods Pending.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /root/exam/task1
kapply <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: echo, namespace: default}
spec:
  replicas: 1
  selector: {matchLabels: {app: echo}}
  template:
    metadata: {labels: {app: echo}}
    spec:
      nodeSelector: {kubernetes.io/hostname: ckne1-control-plane}
      containers:
      - name: echo
        image: $HTTP_ECHO_IMAGE
        args: ["-listen=:8080", "-text=ok"]
        ports: [{name: http, containerPort: 8080}]
---
apiVersion: v1
kind: Service
metadata: {name: echo, namespace: default}
spec:
  selector: {app: echo}
  ports: [{name: http, port: 8080, targetPort: http}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: probe, namespace: default}
spec:
  replicas: 1
  selector: {matchLabels: {app: probe}}
  template:
    metadata: {labels: {app: probe}}
    spec:
      nodeSelector: {kubernetes.io/hostname: ckne1-worker}
      containers:
      - {name: probe, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
YAML
# images on the nodes already (no CNI needed to pull)
prepull "$HTTP_ECHO_IMAGE"
ssh -o BatchMode=yes ckne1-worker "crictl pull $NETSHOOT_IMAGE >/dev/null" || log "warn: prepull on worker failed"
