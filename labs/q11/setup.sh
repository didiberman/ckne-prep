#!/usr/bin/env bash
# Q11 - Native sidecar with conntrack and capabilities. Host ckne1074.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: orinoco}
---
apiVersion: v1
kind: Service
metadata: {name: collector, namespace: orinoco}
spec:
  clusterIP: None
  selector: {app: collector}
  ports: [{port: 80}]
---
apiVersion: apps/v1
kind: StatefulSet
metadata: {name: collector, namespace: orinoco}
spec:
  serviceName: collector
  replicas: 1
  selector: {matchLabels: {app: collector}}
  template:
    metadata: {labels: {app: collector}}
    spec:
      containers:
      - name: collector
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do curl -s -m 2 -o /dev/null http://ingest.orinoco; curl -s -m 2 -o /dev/null https://kubernetes.default.svc -k; sleep 4; done"]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: ingest, namespace: orinoco}
spec:
  replicas: 1
  selector: {matchLabels: {app: ingest}}
  template:
    metadata: {labels: {app: ingest}}
    spec:
      containers:
      - {name: ingest, image: $WHOAMI_IMAGE, ports: [{containerPort: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: ingest, namespace: orinoco}
spec:
  selector: {app: ingest}
  ports: [{port: 80}]
YAML
pods_ready orinoco
prepull alpine
