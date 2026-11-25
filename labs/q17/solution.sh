#!/usr/bin/env bash
# Q17 - Solution: initContainer with nftables NAT redirect
# Run on: ckne2705
set -e

# Step 1 - Fill in the rules: traffic arriving on 8080 goes to nginx on 80
sed -e 's/FROM_PORT/8080/' -e 's/TO_PORT/80/' /course/17/nft_rules > /tmp/nft_rules
cat /tmp/nft_rules

# The Pod can't read files on the host -> ship the rules as a ConfigMap
kubectl -n danube create configmap nft-rules --from-file=nft_rules=/tmp/nft_rules

# Step 2 - Add the initContainer. All containers of a Pod share one network
#   namespace, so the rules it loads stay active for nginx. NET_ADMIN is the only
#   capability needed.
#   (in the exam: kubectl -n danube edit deploy proxy-app)
kubectl -n danube patch deploy proxy-app --type=strategic -p '
spec:
  template:
    spec:
      initContainers:
      - name: nft-redirect
        image: alpine
        command: ["sh", "-c", "apk add --no-cache nftables && nft -f /rules/nft_rules && nft list ruleset"]
        securityContext:
          capabilities:
            add: ["NET_ADMIN"]
        volumeMounts:
        - name: nft-rules
          mountPath: /rules
      volumes:
      - name: nft-rules
        configMap:
          name: nft-rules
'
kubectl -n danube rollout status deploy/proxy-app

# Step 3 - Test the Service on port 1234 -> nginx welcome page
kubectl -n danube logs deploy/proxy-app -c nft-redirect | tail -6
curl -s "http://$(kubectl -n danube get svc proxy-svc -o jsonpath='{.spec.clusterIP}'):1234" | grep title
