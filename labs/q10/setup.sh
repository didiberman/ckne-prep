#!/usr/bin/env bash
# Q10 - tcpdump a Pod and find the receiver. Host ckne9348.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/10
# Which receiver gets the real code is random per lab (answer kept for verify.sh only)
TARGET=$(( RANDOM % 3 + 1 ))
install -m 0600 /dev/null /var/lib/ckne/q10-answer
echo "receiver-$TARGET" > /var/lib/ckne/q10-answer

codes=()
for i in 1 2 3; do
  if (( i == TARGET )); then codes+=("b93fea46"); else codes+=("$(head -c4 /dev/urandom | od -An -tx1 | tr -d ' \n')"); fi
done
SCRIPT=$(cat <<SH
while true; do
  for i in 1 2 3; do
    case \$i in 1) c=${codes[0]};; 2) c=${codes[1]};; 3) c=${codes[2]};; esac
    ip=\$(dig +short receiver-\$i.volga.svc.cluster.local | head -1)
    curl -s -m 2 -o /dev/null -X POST -H 'Host: api' -H 'Content-Type: text/plain' --data "code=\$c" "http://\$ip/submit"
  done
  sleep 3
done
SH
)
B64=$(printf '%s' "$SCRIPT" | base64 -w0)

{
cat <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: volga}
---
apiVersion: v1
kind: Pod
metadata:
  name: inspect-me
  namespace: volga
  labels: {app: inspect-me}
spec:
  containers:
  - name: app
    image: $NETSHOOT_IMAGE
    command: ["sh", "-c", "while true; do curl -s -m 2 -o /dev/null http://receiver-1.volga/health; nslookup -timeout=2 receiver-2.volga >/dev/null 2>&1; sleep 1; done"]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: sender, namespace: volga}
spec:
  replicas: 1
  selector: {matchLabels: {app: sender}}
  template:
    metadata: {labels: {app: sender}}
    spec:
      containers:
      - name: sender
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "echo $B64 | base64 -d | sh"]
YAML
for i in 1 2 3; do
cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: receiver-$i, namespace: volga}
spec:
  replicas: 1
  selector: {matchLabels: {app: receiver-$i}}
  template:
    metadata: {labels: {app: receiver-$i}}
    spec:
      containers:
      - name: receiver
        image: $WHOAMI_IMAGE
        ports: [{containerPort: 80}]
---
apiVersion: v1
kind: Service
metadata: {name: receiver-$i, namespace: volga}
spec:
  selector: {app: receiver-$i}
  ports: [{port: 80, targetPort: 80}]
YAML
done
} | kapply
pods_ready volga
prepull "$NETSHOOT_IMAGE"
