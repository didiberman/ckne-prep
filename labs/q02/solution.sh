#!/usr/bin/env bash
# Q2 - Solution: additional NetworkPolicies in a locked-down namespace
# Run on: ckne8532
set -e

# Look at the labels first (all workloads use app=<name>):
#   kubectl -n congo-payments get pods --show-labels
#
# The existing deny-all blocks ingress AND egress for every Pod in congo-payments,
# so each connection must be opened at both ends that live in this namespace:
#   payments -> DNS          : egress on payments
#   payments -> database     : egress on payments + ingress on database
#   checkout/analytics -> payments : ingress on payments

kubectl apply -f - <<'YAML'
# 1 + 2) payments may talk to CoreDNS and to the database
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: payments-egress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: payments
  policyTypes:
  - Egress
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: kube-system
      podSelector:
        matchLabels:
          k8s-app: kube-dns
    ports:
    - protocol: UDP
      port: 53
    - protocol: TCP
      port: 53
  - to:
    - podSelector:
        matchLabels:
          app: database
    ports:
    - protocol: TCP
      port: 5432
---
# 2) the database accepts payments on 5432
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: database-ingress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: database
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: payments
    ports:
    - protocol: TCP
      port: 5432
---
# 3 + 4) payments accepts checkout on 8080 and analytics on 9090
#   namespaceSelector + podSelector in the SAME item = "this pod in that namespace"
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: payments-ingress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: payments
  policyTypes:
  - Ingress
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: congo-checkout
      podSelector:
        matchLabels:
          app: checkout
    ports:
    - protocol: TCP
      port: 8080
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: congo-analytics
      podSelector:
        matchLabels:
          app: analytics
    ports:
    - protocol: TCP
      port: 9090
YAML

# Test with the commands from the question
sleep 5
kubectl -n congo-payments exec deploy/payments -- nslookup kubernetes.default.svc.cluster.local
kubectl -n congo-payments exec deploy/payments -- curl -s -m 3 database.congo-payments:5432 | head -1
kubectl -n congo-checkout exec deploy/checkout -- curl -s -m 3 payments.congo-payments:8080 | head -1
kubectl -n congo-analytics exec deploy/analytics -- curl -s -m 3 payments.congo-payments:9090 | head -1
