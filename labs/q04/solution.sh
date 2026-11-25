#!/usr/bin/env bash
# Q4 - Solution: fix targetPort, scale, LoadBalancer without NodePort
# Run on: ckne2705
set -e

# Step 1 - Which port does the container really listen on?  -> 8080
kubectl -n thames get deploy req-multiple -o jsonpath='{.spec.template.spec.containers[0].ports}'; echo
kubectl -n thames get svc req-multiple -o jsonpath='{.spec.ports}'; echo      # targetPort is 8000 (wrong)

# Step 2 - Scale to 3 replicas
kubectl -n thames scale deploy req-multiple --replicas=3

# Step 3 - Fix targetPort and turn the Service into a LoadBalancer without NodePorts.
#   allocateLoadBalancerNodePorts: false = "don't allocate NodePorts" (MetalLB doesn't need them)
#   (in the exam: kubectl -n thames edit svc req-multiple)
kubectl -n thames patch svc req-multiple --type=merge -p '
spec:
  type: LoadBalancer
  allocateLoadBalancerNodePorts: false
  ports:
  - port: 80
    protocol: TCP
    targetPort: 8080
'

# Check: TYPE LoadBalancer, an EXTERNAL-IP, and PORT(S) shows "80/TCP" (no ":3xxxx")
kubectl -n thames rollout status deploy req-multiple
sleep 5
kubectl -n thames get svc req-multiple
curl -s "http://$(kubectl -n thames get svc req-multiple -o jsonpath='{.status.loadBalancer.ingress[0].ip}')" | head -3
