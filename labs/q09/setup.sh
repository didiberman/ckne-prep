#!/usr/bin/env bash
# Q9 - Cilium Layer 7 egress policy. Host ckne1074.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: tagus}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: inventory, namespace: tagus}
spec:
  replicas: 2
  selector: {matchLabels: {app: inventory}}
  template:
    metadata: {labels: {app: inventory}}
    spec:
      containers:
      - name: inventory
        image: $WHOAMI_IMAGE
        args: ["--port", "8080", "--name", "inventory"]
        ports: [{containerPort: 8080}]
---
apiVersion: v1
kind: Service
metadata: {name: inventory, namespace: tagus}
spec:
  selector: {app: inventory}
  ports: [{port: 8080, targetPort: 8080}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: reporter, namespace: tagus}
spec:
  replicas: 1
  selector: {matchLabels: {app: reporter}}
  template:
    metadata: {labels: {app: reporter}}
    spec:
      containers:
      - {name: reporter, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: auditor, namespace: tagus}
spec:
  replicas: 1
  selector: {matchLabels: {app: auditor}}
  template:
    metadata:
      labels: {app: auditor}
      annotations: {kubectl.kubernetes.io/default-container: auditor}
    spec:
      containers:
      - {name: auditor, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
      - name: web
        image: $WHOAMI_IMAGE
        args: ["--port", "80", "--name", "auditor"]
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: auditor, namespace: tagus}
spec:
  selector: {app: auditor}
  ports: [{port: 80, targetPort: 80}]
YAML
pods_ready tagus
rollout kube-system deploy/hubble-relay
