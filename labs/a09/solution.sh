#!/usr/bin/env bash
# A-09 - Solution: find the failing call with tracing
# Run on: ckne-taska-09
set -e

# Step 1 - Jaeger (UI: http://<node-ip>:30009/jaeger/, or the "Jaeger" tab). Search service
#   cart.retail, tag error=true: the failing span is cart -> pricing with
#   http.status_code=503, response_flags=UH ("no healthy upstream") and
#   upstream_cluster outbound|8080|v2|pricing.retail.svc.cluster.local.
#   The same from the command line (Jaeger HTTP API):
curl -s "http://127.0.0.1:30009/jaeger/api/traces?service=cart.retail&tags=%7B%22error%22%3A%22true%22%7D&limit=1&lookback=5m" |
  jq -r '.data[0].spans[] | select(any(.tags[]; .key == "error")) | [.operationName, (.tags[] | select(.key | test("status_code|response_flags|upstream_cluster$")) | "\(.key)=\(.value)")] | join("  ")' || true

# Step 2 - Subset v2 has no healthy endpoints: compare its selector with the Pod labels
kubectl -n retail get destinationrule pricing -o yaml | sed -n '/^spec:/,$p'
kubectl -n retail get pods -l app=pricing --show-labels
#   -> subset v2 requires version=v2 AND release=canary, but the v2 Pods only have version=v2
#   (istioctl -n retail proxy-config endpoints deploy/cart | grep pricing  shows no v2 endpoint)

# Step 3 - Fix the DestinationRule (pod labels must not change): drop the extra label
kubectl -n retail patch destinationrule pricing --type=json -p '[
  {"op": "replace", "path": "/spec/subsets/1/labels", "value": {"version": "v2"}}
]'

# Step 4 - Check: all 200, about one in five from pricing-v2
sleep 5
kubectl -n retail exec deploy/shopper -c client -- sh -c \
  'for i in $(seq 1 10); do c=$(curl -s -o /tmp/b -w "%{http_code}" http://web-ui:8080/); echo "$c $(cat /tmp/b)"; done'
