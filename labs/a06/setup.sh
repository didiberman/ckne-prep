#!/usr/bin/env bash
# Isovalent task A-06 - NetworkPolicy: only app=client may reach server. Host ckne-taska-06.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /root/exam/task6
client() { # name label-yaml
  cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: $1, namespace: default}
spec:
  replicas: 1
  selector: {matchLabels: {app: $2}}
  template:
    metadata: {labels: {app: $2}}
    spec:
      containers:
      - {name: $1, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
YAML
}
{
  cat <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: server, namespace: default}
spec:
  replicas: 1
  selector: {matchLabels: {app: server}}
  template:
    metadata: {labels: {app: server}}
    spec:
      containers:
      - name: server
        image: $HTTP_ECHO_IMAGE
        args: ["-listen=:8080", "-text=server ok"]
        ports: [{name: http, containerPort: 8080}]
---
apiVersion: v1
kind: Service
metadata: {name: server, namespace: default}
spec:
  selector: {app: server}
  ports: [{name: http, port: 80, targetPort: http}]
---
apiVersion: v1
kind: Pod
metadata: {name: unlabeled, namespace: default}
spec:
  containers:
  - {name: unlabeled, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
YAML
  client client client
  client other-client other
} | kapply
for d in server client other-client; do rollout default "deploy/$d"; done
kubectl wait pod/unlabeled --for=condition=Ready --timeout=300s
baseline workloads -n default deploy/server deploy/client deploy/other-client pod/unlabeled
