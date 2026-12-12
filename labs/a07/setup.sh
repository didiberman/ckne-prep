#!/usr/bin/env bash
# Isovalent task A-07 - Istio PeerAuthentication STRICT mTLS (sidecar mode). Host ckne-taska-07.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

install_istioctl
retry 3 30 istioctl install -y --set profile=minimal
rollout istio-system deploy/istiod
mkdir -p /root/exam/task7

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: payments, labels: {istio-injection: enabled}}
---
apiVersion: v1
kind: Namespace
metadata: {name: checkout, labels: {istio-injection: enabled}}
---
apiVersion: v1
kind: Namespace
metadata: {name: legacy}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: ledger, namespace: payments}
spec:
  replicas: 1
  selector: {matchLabels: {app: ledger}}
  template:
    metadata: {labels: {app: ledger}}
    spec:
      containers:
      - name: ledger
        image: $HTTP_ECHO_IMAGE
        args: ["-listen=:8080", "-text=ledger ok"]
        ports: [{name: http, containerPort: 8080}]
---
apiVersion: v1
kind: Service
metadata: {name: ledger, namespace: payments}
spec:
  selector: {app: ledger}
  ports: [{name: http, port: 8080, targetPort: http}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: checkout, namespace: checkout}
spec:
  replicas: 1
  selector: {matchLabels: {app: checkout}}
  template:
    metadata: {labels: {app: checkout}}
    spec:
      containers:
      - {name: client, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: batch-report, namespace: legacy}
spec:
  replicas: 1
  selector: {matchLabels: {app: batch-report}}
  template:
    metadata: {labels: {app: batch-report}}
    spec:
      containers:
      - {name: batch-report, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
YAML
rollout payments deploy/ledger
rollout checkout deploy/checkout
rollout legacy deploy/batch-report
for ns in payments checkout; do
  kubectl -n "$ns" get pods -o jsonpath='{.items[*].spec.initContainers[*].name} {.items[*].spec.containers[*].name}' | grep -qw istio-proxy || { log "no sidecar in $ns"; exit 1; }
done
retry 20 3 bash -c "[[ \$(kubectl -n checkout exec deploy/checkout -c client -- curl -s -o /dev/null -w '%{http_code}' --max-time 4 http://ledger.payments:8080/) == 200 ]]"
retry 20 3 bash -c "[[ \$(kubectl -n legacy exec deploy/batch-report -- curl -s -o /dev/null -w '%{http_code}' --max-time 4 http://ledger.payments:8080/) == 200 ]]"
baseline legacy-ns ns/legacy
baseline legacy -n legacy deploy/batch-report
