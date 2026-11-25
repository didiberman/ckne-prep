#!/usr/bin/env bash
# Q1 - Cilium per-Service LB algorithm. Host ckne1074.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/1
# The values Cilium was installed with (exactly what `helm get values` returns)
helm get values cilium -n kube-system -o yaml > /course/1/values.yaml

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata:
  name: rhine
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: backend
  namespace: rhine
spec:
  replicas: 3
  selector:
    matchLabels:
      app: backend
  template:
    metadata:
      labels:
        app: backend
    spec:
      containers:
      - name: backend
        image: $WHOAMI_IMAGE
        ports:
        - containerPort: 80
---
apiVersion: v1
kind: Service
metadata:
  name: backend-svc
  namespace: rhine
spec:
  type: NodePort
  selector:
    app: backend
  ports:
  - port: 80
    targetPort: 80
    nodePort: 30001
YAML
rollout rhine deploy/backend
