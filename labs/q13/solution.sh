#!/usr/bin/env bash
# Q13 - Solution: externalTrafficPolicy and session affinity
# Run on: ckne8532
set -e

kubectl -n ganges get svc          # the NodePort Service is "gaming-stream"

# 1) externalTrafficPolicy: Local   -> only Pods on the receiving node
# 2) sessionAffinity: ClientIP + timeoutSeconds 3600
#    (in the exam: kubectl -n ganges edit svc gaming-stream)
kubectl -n ganges patch svc gaming-stream --type=merge -p '
spec:
  externalTrafficPolicy: Local
  sessionAffinity: ClientIP
  sessionAffinityConfig:
    clientIP:
      timeoutSeconds: 3600
'

# Test from the "main terminal" (outside the cluster):
#   .31 has the Pods -> answers; .32 has none -> no answer
sleep 5
ssh terminal 'curl -s -m 3 192.168.100.31:30013 | grep Hostname'
ssh terminal 'curl -s -m 3 192.168.100.32:30013 || echo "no answer from .32 (expected)"'
