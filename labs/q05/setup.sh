#!/usr/bin/env bash
# Q5 - WireGuard transparent encryption. Hosts ckne8532 (+ ckne8532-node1).
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env
source /etc/ckne/env

mkdir -p /course/5
kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: douro}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: server, namespace: douro}
spec:
  replicas: 1
  selector: {matchLabels: {app: server}}
  template:
    metadata: {labels: {app: server}}
    spec:
      nodeSelector: {kubernetes.io/hostname: $CP_NAME}
      containers:
      - name: server
        image: $WHOAMI_IMAGE
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: server, namespace: douro}
spec:
  selector: {app: server}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: client, namespace: douro}
spec:
  replicas: 1
  selector: {matchLabels: {app: client}}
  template:
    metadata: {labels: {app: client}}
    spec:
      nodeSelector: {kubernetes.io/hostname: $CP_NAME-node1}
      containers:
      - name: client
        image: $NETSHOOT_IMAGE
        command:
        - sh
        - -c
        - |
          i=0
          while true; do
            i=\$((i+1))
            curl -s -m 2 -o /dev/null -X POST http://server.douro/payments \
              -d "card=4111-1111-1111-1111&cvc=737&amount=\$((i % 500 + 10)).99&id=\$i" && echo "sent payment \$i"
            sleep 2
          done
YAML
rollout douro deploy/server
rollout douro deploy/client
