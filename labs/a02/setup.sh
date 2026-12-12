#!/usr/bin/env bash
# Isovalent task A-02 - Repair a Service. Host ckne-taska-02.
# The web Pods listen on 8080, the Service sends to targetPort 80: the Pods are listed as
# endpoints (selector matches), but every connection is refused.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

kapply <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: default, labels: {app: web}}
spec:
  replicas: 2
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      containers:
      - name: web
        image: $HTTP_ECHO_IMAGE
        args: ["-listen=:8080", "-text=hello from web"]
        ports: [{name: http, containerPort: 8080}]
        readinessProbe: {httpGet: {path: /, port: http}, periodSeconds: 5}
---
apiVersion: v1
kind: Service
metadata: {name: web, namespace: default}
spec:
  selector: {app: web}
  ports: [{name: http, port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: test-client, namespace: default}
spec:
  replicas: 1
  selector: {matchLabels: {app: test-client}}
  template:
    metadata: {labels: {app: test-client}}
    spec:
      containers:
      - name: test-client
        image: $NETSHOOT_IMAGE
        command: ["sleep", "infinity"]
YAML
rollout default deploy/web
rollout default deploy/test-client
baseline web -n default deploy/web
