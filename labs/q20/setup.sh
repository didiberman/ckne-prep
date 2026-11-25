#!/usr/bin/env bash
# Q20 - Service without selector + manual EndpointSlice. Host ckne5291.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: tigris-east-lb}
---
apiVersion: v1
kind: Namespace
metadata: {name: tigris-east-a}
---
apiVersion: v1
kind: Namespace
metadata: {name: tigris-east-b}
---
# "Pods cannot be created in tigris-east-a"
apiVersion: v1
kind: ResourceQuota
metadata: {name: no-pods, namespace: tigris-east-a}
spec:
  hard: {pods: "0"}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: inspector, namespace: tigris-east-b}
spec:
  replicas: 3
  selector: {matchLabels: {app: inspector, zone: east-b}}
  template:
    metadata: {labels: {app: inspector, zone: east-b}}
    spec:
      containers:
      - name: inspector
        image: $WHOAMI_IMAGE
        args: ["--port", "8080", "--name", "inspector-east-b"]
        ports: [{containerPort: 8080, name: http}]
---
apiVersion: v1
kind: Service
metadata: {name: inspector, namespace: tigris-east-b}
spec:
  selector: {app: inspector, zone: east-b}
  ports: [{name: http, port: 80, targetPort: http}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: monitor, namespace: tigris-east-lb}
spec:
  replicas: 1
  selector: {matchLabels: {app: monitor}}
  template:
    metadata: {labels: {app: monitor}}
    spec:
      containers:
      - name: monitor
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do curl -s -m 3 -o /dev/null -w 'inspector.tigris-east-a %{http_code}\\\\n' http://inspector.tigris-east-a:80/ || echo 'inspector.tigris-east-a FAILED'; sleep 5; done"]
YAML
pods_ready tigris-east-b
pods_ready tigris-east-lb
baseline q20-b deploy,svc -n tigris-east-b
baseline q20-lb deploy,svc,netpol -n tigris-east-lb
baseline q20-a-quota resourcequota -n tigris-east-a
