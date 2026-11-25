#!/usr/bin/env bash
# Q20 - Solution: Service without selector + manual EndpointSlice
# Run on: ckne5291
set -e

# Step 1 - Collect the facts from tigris-east-b
kubectl -n tigris-east-b get svc inspector -o yaml | grep -A5 ports:   # port 80 -> targetPort "http"
kubectl -n tigris-east-b get pods -o wide                               # the 3 inspector Pod IPs
kubectl -n tigris-east-b get deploy inspector -o jsonpath='{.spec.template.spec.containers[0].ports}'; echo  # http = 8080

IPS=$(kubectl -n tigris-east-b get pods -l app=inspector -o jsonpath='{.items[*].status.podIP}')
read -r IP1 IP2 IP3 <<< "$IPS"
echo "inspector Pods: $IP1 $IP2 $IP3"

# Step 2 - Service without selector + EndpointSlice pointing to those Pods.
#   - the label kubernetes.io/service-name links the slice to the Service
#   - the slice port is the POD port (8080) and its name must match the Service port name
kubectl apply -f - <<YAML
apiVersion: v1
kind: Service
metadata:
  name: inspector
  namespace: tigris-east-a
spec:
  ports:
  - name: http
    port: 80
    targetPort: 8080
    protocol: TCP
---
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: inspector-1
  namespace: tigris-east-a
  labels:
    kubernetes.io/service-name: inspector
addressType: IPv4
ports:
- name: http
  port: 8080
  protocol: TCP
endpoints:
- addresses: ["$IP1"]
- addresses: ["$IP2"]
- addresses: ["$IP3"]
YAML

# Test (read-only exec into monitor)
sleep 5
kubectl -n tigris-east-a get svc,endpointslice
kubectl -n tigris-east-lb exec deploy/monitor -- curl -s -m 3 inspector.tigris-east-a:80 | head -2
