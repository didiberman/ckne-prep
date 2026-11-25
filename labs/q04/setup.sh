#!/usr/bin/env bash
# Q4 - Service targetPort, scale, LoadBalancer without NodePort (MetalLB). Host ckne2705.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

retry 5 5 kubectl apply -f "https://raw.githubusercontent.com/metallb/metallb/$METALLB_VERSION/config/manifests/metallb-native.yaml"
rollout metallb-system deploy/controller
rollout metallb-system ds/speaker
kapply <<YAML
apiVersion: metallb.io/v1beta1
kind: IPAddressPool
metadata:
  name: default-pool
  namespace: metallb-system
spec:
  addresses:
  - 192.168.100.200-192.168.100.220
---
apiVersion: metallb.io/v1beta1
kind: L2Advertisement
metadata:
  name: default
  namespace: metallb-system
spec:
  ipAddressPools: [default-pool]
---
apiVersion: v1
kind: Namespace
metadata: {name: thames}
---
apiVersion: apps/v1
kind: Deployment
metadata:
  name: req-multiple
  namespace: thames
spec:
  replicas: 1
  selector: {matchLabels: {app: req-multiple}}
  template:
    metadata: {labels: {app: req-multiple}}
    spec:
      containers:
      - name: req-multiple
        image: $WHOAMI_IMAGE
        args: ["--port", "8080", "--name", "req-multiple"]
        ports:
        - containerPort: 8080
---
apiVersion: v1
kind: Service
metadata:
  name: req-multiple
  namespace: thames
spec:
  selector: {app: req-multiple}
  ports:
  - port: 80
    protocol: TCP
    targetPort: 8000
YAML
rollout thames deploy/req-multiple
