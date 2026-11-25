#!/usr/bin/env bash
# Q14 - Policy audit mode, deny policies, Hubble AUDIT flows. Host ckne4619.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/14
kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: yukon-messenger}
---
apiVersion: v1
kind: Namespace
metadata: {name: yukon-client}
---
apiVersion: v1
kind: Service
metadata: {name: messenger, namespace: yukon-messenger}
spec:
  selector: {app: messenger}
  ports:
  - {name: api, port: 2222, targetPort: 2222}
  - {name: admin, port: 9999, targetPort: 9999}
---
apiVersion: apps/v1
kind: StatefulSet
metadata: {name: messenger, namespace: yukon-messenger}
spec:
  serviceName: messenger
  replicas: 1
  selector: {matchLabels: {app: messenger}}
  template:
    metadata:
      labels: {app: messenger}
      annotations: {kubectl.kubernetes.io/default-container: messenger}
    spec:
      containers:
      - {name: messenger, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
      - name: api
        image: $WHOAMI_IMAGE
        args: ["--port", "2222", "--name", "messenger-api"]
        ports: [{containerPort: 2222}]
      - name: admin
        image: $WHOAMI_IMAGE
        args: ["--port", "9999", "--name", "messenger-admin"]
        ports: [{containerPort: 9999}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: client-v1, namespace: yukon-client}
spec:
  replicas: 1
  selector: {matchLabels: {app: client-v1}}
  template:
    metadata: {labels: {app: client-v1}}
    spec:
      containers:
      - {name: client, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: client-v2, namespace: yukon-client}
spec:
  replicas: 1
  selector: {matchLabels: {app: client-v2}}
  template:
    metadata:
      labels: {app: client-v2}
      annotations: {kubectl.kubernetes.io/default-container: client}
    spec:
      containers:
      - {name: client, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
      - name: web
        image: $WHOAMI_IMAGE
        args: ["--port", "80", "--name", "client-v2"]
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: client-v2, namespace: yukon-client}
spec:
  selector: {app: client-v2}
  ports: [{port: 80, targetPort: 80}]
YAML
pods_ready yukon-messenger
pods_ready yukon-client
rollout kube-system deploy/hubble-relay
rollout kube-system deploy/hubble-ui
