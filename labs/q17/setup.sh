#!/usr/bin/env bash
# Q17 - initContainer with nftables NAT redirect. Host ckne2705.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/17
cp files/nft_rules /course/17/nft_rules
kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: danube}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: proxy-app, namespace: danube}
spec:
  replicas: 2
  selector: {matchLabels: {app: proxy-app}}
  template:
    metadata: {labels: {app: proxy-app}}
    spec:
      containers:
      - name: nginx
        image: $NGINX_IMAGE
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: proxy-svc, namespace: danube}
spec:
  selector: {app: proxy-app}
  ports: [{port: 1234, targetPort: 8080}]
YAML
rollout danube deploy/proxy-app
prepull alpine
baseline q17-svc svc proxy-svc -n danube
