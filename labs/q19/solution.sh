#!/usr/bin/env bash
# Q19 - Solution: CoreDNS query logging and rewrite
# Run on: ckne8532
set -e

# Steps 1+2 - Add two plugins to the ".:53 { }" block of the Corefile:
#
#   .:53 {
#       errors
#       log                                                    <- query logging
#       rewrite name legacy-api.indus.svc.cluster.local api.indus.svc.cluster.local
#       health {
#       ...
#
#   (in the exam: kubectl -n kube-system edit cm coredns)
kubectl -n kube-system get cm coredns -o yaml > /tmp/coredns.yaml
sed -i 's/^        errors$/        errors\n        log\n        rewrite name legacy-api.indus.svc.cluster.local api.indus.svc.cluster.local/' /tmp/coredns.yaml
grep -A4 '\.:53' /tmp/coredns.yaml
kubectl apply -f /tmp/coredns.yaml

kubectl -n kube-system rollout restart deploy coredns
kubectl -n kube-system rollout status deploy coredns

# Check: legacy-api.indus now resolves to the ClusterIP of Service api
sleep 20
kubectl -n indus get svc api
kubectl -n indus exec deploy/dashboard -- nslookup legacy-api.indus

# Step 3 - CoreDNS log lines of the rewritten queries.
#   Only the exact name legacy-api.indus.svc.cluster.local. - the search-path
#   variants (legacy-api.indus.indus.svc..., legacy-api.indus.cluster.local., ...)
#   are failed lookups, not rewritten queries.
kubectl -n kube-system logs -l k8s-app=kube-dns --tail=-1 --prefix=false \
  | grep -F ' IN legacy-api.indus.svc.cluster.local. ' > /course/19/coredns.log
head -3 /course/19/coredns.log
