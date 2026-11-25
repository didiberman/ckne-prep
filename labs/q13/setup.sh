#!/usr/bin/env bash
# Q13 - externalTrafficPolicy + session affinity. Hosts ckne8532, ckne8532-node1, terminal.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env
source /etc/ckne/env

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: ganges}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: gaming-stream, namespace: ganges}
spec:
  replicas: 3
  selector: {matchLabels: {app: gaming-stream}}
  template:
    metadata: {labels: {app: gaming-stream}}
    spec:
      nodeSelector: {kubernetes.io/hostname: $CP_NAME}
      containers:
      - name: stream
        image: $WHOAMI_IMAGE
        args: ["--name", "gaming-stream"]
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: gaming-stream, namespace: ganges}
spec:
  type: NodePort
  selector: {app: gaming-stream}
  ports: [{port: 80, targetPort: 80, nodePort: 30013}]
YAML
rollout ganges deploy/gaming-stream
baseline q13-deploy deploy gaming-stream -n ganges
# the "main terminal" must reach both nodes before the learner starts
retry 60 5 ssh -o BatchMode=yes terminal 'curl -s -m 3 192.168.100.31:30013 && curl -s -m 3 192.168.100.32:30013' >/dev/null
