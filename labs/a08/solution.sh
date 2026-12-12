#!/usr/bin/env bash
# A-08 - Solution: restore pod connectivity
# Run on: ckne-taska-08
set -e

# Step 1 - The Service and its endpoint are fine, and the node reaches the Pod directly:
kubectl get svc backend
kubectl get endpointslice -l kubernetes.io/service-name=backend
BACKEND=$(kubectl get pod -l app=backend -o jsonpath='{.items[0].status.podIP}')
curl -s -m 3 "$BACKEND:8080"; echo "   <- node -> pod works"

# Step 2 - Watch the client's retries (every 2 s). Filter on the client's IP: CoreDNS' health
#   probe also uses port 8080 and would show up otherwise.
#   On the bridge cni0 the SYNs arrive (client -> Service IP:8080), and are sent again and again ...
CLIENT=$(kubectl get pod -l app=client -o jsonpath='{.items[0].status.podIP}')
ip -br link show type bridge
timeout 6 tcpdump -ni cni0 "src host $CLIENT and tcp port 8080" -c 3 || true
#   ... but inside the backend Pod nothing arrives:
PID=$(crictl inspect "$(crictl ps -q --name backend | head -1)" | jq .info.pid)
timeout 6 nsenter -t "$PID" -n tcpdump -ni eth0 'tcp port 8080' -c 2 || echo "   <- nothing reached the backend Pod"
#   Lost between "arrives on the node" and "leaves towards the Pod" = routed traffic = FORWARD chain.

# Step 3 - Look at FORWARD (packet counters show what matches)
iptables -L FORWARD -n -v --line-numbers | head -8
iptables -S SEC-HARDENING
#   -> SEC-HARDENING drops pod -> pod TCP to port 8080. (Node -> Pod goes through OUTPUT, so it worked.)

# Step 4 - Remove the cause: unhook the chain, empty it, delete it (do not add ACCEPT rules)
iptables -D FORWARD -j SEC-HARDENING
iptables -F SEC-HARDENING
iptables -X SEC-HARDENING

# Step 5 - Check
kubectl exec deploy/client -- curl -s --max-time 5 backend:8080
