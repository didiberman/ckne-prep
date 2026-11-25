#!/usr/bin/env bash
# Q19 - CoreDNS query logging + rewrite. Host ckne8532.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/19
cp files/corefile-snippet /course/19/corefile-snippet
kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: indus}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: api, namespace: indus}
spec:
  replicas: 2
  selector: {matchLabels: {app: api}}
  template:
    metadata: {labels: {app: api}}
    spec:
      containers:
      - name: api
        image: $WHOAMI_IMAGE
        args: ["--name", "indus-api"]
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: api, namespace: indus}
spec:
  selector: {app: api}
  ports: [{port: 80, targetPort: 80}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: dashboard, namespace: indus}
spec:
  replicas: 1
  selector: {matchLabels: {app: dashboard}}
  template:
    metadata: {labels: {app: dashboard}}
    spec:
      containers:
      - name: dashboard
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do curl -s -m 3 -o /dev/null -w 'legacy-api %{http_code}\\\\n' http://legacy-api.indus/v1/status || echo 'legacy-api unreachable'; sleep 5; done"]
YAML
pods_ready indus
baseline q19-dashboard deploy dashboard -n indus
kubectl -n kube-system get cm coredns -o jsonpath='{.data.Corefile}' > /var/lib/ckne/q19-corefile.orig
