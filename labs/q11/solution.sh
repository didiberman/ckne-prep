#!/usr/bin/env bash
# Q11 - Solution: native sidecar with conntrack
# Run on: ckne1074
set -e

# A native sidecar is an initContainer with restartPolicy: Always.
# iptables and conntrack need NET_ADMIN - and nothing more (no privileged).
# "exec conntrack -E" keeps it in the foreground, logging to stdout.
# (in the exam: kubectl -n orinoco edit sts collector, add under spec.template.spec)
kubectl -n orinoco patch sts collector --type=strategic -p '
spec:
  template:
    spec:
      initContainers:
      - name: audit
        image: alpine
        restartPolicy: Always
        command: ["sh", "-c"]
        args:
        - |
          apk add --no-cache conntrack-tools iptables &&
          iptables -I OUTPUT 1 -m conntrack --ctstate NEW -j ACCEPT &&
          exec conntrack -E -o timestamp
        securityContext:
          runAsUser: 0
          capabilities:
            add: ["NET_ADMIN"]
'

# Check: collector-0 is 2/2 and the sidecar logs connection events
kubectl -n orinoco rollout status sts collector
sleep 15
kubectl -n orinoco get pods
kubectl -n orinoco logs collector-0 -c audit --tail=5
