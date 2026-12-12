#!/usr/bin/env bash
# Isovalent task A-08 - Restore pod connectivity. Host ckne-taska-08.
# Single node, plain bridge CNI (cni0) + kube-proxy, no Cilium. Pod-to-pod traffic is routed
# through the node, so it passes the iptables FORWARD chain - where a rule drops it.
# Node -> Pod traffic leaves through OUTPUT, so it still works.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

kapply <<YAML
apiVersion: apps/v1
kind: Deployment
metadata: {name: backend, namespace: default}
spec:
  replicas: 1
  selector: {matchLabels: {app: backend}}
  template:
    metadata: {labels: {app: backend}}
    spec:
      containers:
      - name: backend
        image: $HTTP_ECHO_IMAGE
        args: ["-listen=:8080", "-text=ok"]
        ports: [{name: http, containerPort: 8080}]
---
apiVersion: v1
kind: Service
metadata: {name: backend, namespace: default}
spec:
  selector: {app: backend}
  ports: [{name: http, port: 8080, targetPort: http}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: client, namespace: default}
spec:
  replicas: 1
  selector: {matchLabels: {app: client}}
  template:
    metadata: {labels: {app: client}}
    spec:
      containers:
      - name: client
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "while true; do curl -s --max-time 1 backend:8080 >/dev/null; sleep 2; done"]
YAML
rollout default deploy/backend
rollout default deploy/client
ip=$(kubectl get pod -l app=backend -o jsonpath='{.items[0].status.podIP}')
retry 10 3 bash -c "curl -s -m 3 $ip:8080 | grep -qx ok"

# the cause: a "hardening" chain hooked into FORWARD that drops new pod-to-pod connections to 8080
iptables -N SEC-HARDENING
iptables -A SEC-HARDENING -s 10.244.0.0/24 -d 10.244.0.0/24 -p tcp --dport 8080 -j DROP
iptables -A SEC-HARDENING -j RETURN
iptables -I FORWARD 1 -j SEC-HARDENING
mkdir -p /var/lib/ckne/baseline
iptables-save -t filter | grep '^-A' | grep -v KUBE- | sort > /var/lib/ckne/baseline/filter.rules
baseline workloads -n default deploy/backend deploy/client svc/backend
