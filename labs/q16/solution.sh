#!/usr/bin/env bash
# Q16 - Solution: NetworkPolicy for a team CoreDNS
# Run on: ckne5291
set -e

# Labels first:
#   kubectl -n loire-dns get pods --show-labels          -> app=loire-coredns
#   kubectl -n loire-monitoring get pods --show-labels   -> app=dns-scraper
#
# Only Ingress is restricted, so CoreDNS can still forward queries upstream.
# Anything not listed below is denied.
kubectl apply -f - <<'YAML'
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: coredns
  namespace: loire-dns
spec:
  podSelector:
    matchLabels:
      app: loire-coredns
  policyTypes:
  - Ingress
  ingress:
  # 1) DNS from either namespace (two separate items = OR)
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-monitoring
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-app
    ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
  # 2) metrics only from dns-scraper (namespace AND pod in ONE item)
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-monitoring
      podSelector:
        matchLabels:
          app: dns-scraper
    ports:
    - protocol: TCP
      port: 9153
YAML

# Test
sleep 8
kubectl -n loire-app exec deploy/api -- nslookup db.loire.internal
