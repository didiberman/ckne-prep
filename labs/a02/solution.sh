#!/usr/bin/env bash
# A-02 - Solution: Repair a Service
# Run on: ckne-taska-02
set -e

# Step 1 - Where does the Service send traffic?
kubectl get svc web -o wide
kubectl get endpointslice -l kubernetes.io/service-name=web
#   -> the endpoints ARE the web Pods, but on port 80

# Step 2 - Which port do the Pods actually listen on?
kubectl get deploy web -o jsonpath='{.spec.template.spec.containers[0].ports}'; echo
#   -> containerPort 8080 (named "http"). Nothing listens on 80, so every connection is refused.
#   (Proof: kubectl exec deploy/test-client -- curl -s <pod-ip>:8080 answers, <pod-ip>:80 does not.)

# Step 3 - Point the Service's targetPort at 8080 (kubectl edit svc web works too).
#   Keep port 80: clients call http://web without a port.
kubectl patch svc web --type=json -p '[{"op":"replace","path":"/spec/ports/0/targetPort","value":8080}]'

# Step 4 - Check
sleep 2
kubectl exec deploy/test-client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 http://web
