#!/usr/bin/env bash
# Q3 - Istio ambient, waypoint, AuthorizationPolicy. Host ckne9348.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

install_gateway_api_crds
install_istioctl
retry 3 30 istioctl install -y --set profile=ambient
rollout istio-system deploy/istiod
rollout istio-system ds/ztunnel
rollout istio-system ds/istio-cni-node

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: seine}
---
apiVersion: v1
kind: ServiceAccount
metadata: {name: ledger, namespace: seine}
---
apiVersion: v1
kind: ServiceAccount
metadata: {name: billing, namespace: seine}
---
apiVersion: v1
kind: ServiceAccount
metadata: {name: analytics, namespace: seine}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: ledger, namespace: seine}
spec:
  replicas: 1
  selector: {matchLabels: {app: ledger}}
  template:
    metadata: {labels: {app: ledger}}
    spec:
      serviceAccountName: ledger
      containers:
      - name: ledger
        image: $WHOAMI_IMAGE
        args: ["--port", "8080"]
        ports: [{containerPort: 8080, name: http}]
---
apiVersion: v1
kind: Service
metadata: {name: ledger, namespace: seine}
spec:
  selector: {app: ledger}
  ports: [{name: http, port: 8080, targetPort: 8080}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: billing, namespace: seine}
spec:
  replicas: 1
  selector: {matchLabels: {app: billing}}
  template:
    metadata: {labels: {app: billing}}
    spec:
      serviceAccountName: billing
      containers:
      - {name: billing, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: analytics, namespace: seine}
spec:
  replicas: 1
  selector: {matchLabels: {app: analytics}}
  template:
    metadata: {labels: {app: analytics}}
    spec:
      serviceAccountName: analytics
      containers:
      - {name: analytics, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
YAML
# waypoint exists but is not used yet (namespace not enrolled, nothing labelled)
retry 10 10 istioctl waypoint apply -n seine --name waypoint
retry 60 5 bash -c '[[ $(kubectl -n seine get gateway waypoint -o jsonpath="{.status.conditions[?(@.type==\"Programmed\")].status}") == True ]]'
pods_ready seine
