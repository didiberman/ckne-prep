#!/usr/bin/env bash
# Q14 - Solution: policy audit mode, deny policies, Hubble AUDIT flows
# Run on: ckne4619
set -e

# Step 1 - Enable audit mode for the whole cluster (keep existing values)
cilium upgrade --reuse-values --set policyAuditMode=true
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium

# Step 2 - Deny policies.
#   IMPORTANT: a policy that only has deny rules still switches the Pod into
#   default-deny for that direction - DNS and every other connection would be
#   denied (AUDITed) too. "enableDefaultDeny: egress: false" prevents that, so
#   only the listed traffic is denied. (Alternative: also add an allow-all rule
#   "egress: - toEntities: [all]".)
kubectl apply -f - <<'YAML'
# client-v1 -> messenger on any port
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: deny-client-v1
  namespace: yukon-client
spec:
  endpointSelector:
    matchLabels:
      app: client-v1
  enableDefaultDeny:
    egress: false
  egressDeny:
  - toEndpoints:
    - matchLabels:
        app: messenger
        io.kubernetes.pod.namespace: yukon-messenger
---
# client-v2 -> messenger only on the admin port 9999
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: deny-client-v2-admin
  namespace: yukon-client
spec:
  endpointSelector:
    matchLabels:
      app: client-v2
  enableDefaultDeny:
    egress: false
  egressDeny:
  - toEndpoints:
    - matchLabels:
        app: messenger
        io.kubernetes.pod.namespace: yukon-messenger
    toPorts:
    - ports:
      - port: "9999"
        protocol: TCP
---
# messenger -> internet ("world" = everything outside the cluster)
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: deny-messenger-internet
  namespace: yukon-messenger
spec:
  endpointSelector:
    matchLabels:
      app: messenger
  enableDefaultDeny:
    egress: false
  egressDeny:
  - toEntities:
    - world
YAML
sleep 10

# Step 3 - Produce the three connections, then find them in Hubble
kubectl -n yukon-client exec deploy/client-v1 -- curl -s -m 3 -o /dev/null messenger.yukon-messenger:2222
kubectl -n yukon-client exec deploy/client-v2 -- curl -s -m 3 -o /dev/null messenger.yukon-messenger:9999
kubectl -n yukon-messenger exec sts/messenger -- curl -s -m 3 -o /dev/null http://1.1.1.1
sleep 3

cilium hubble port-forward &
PF=$!
sleep 5
hubble observe --verdict AUDIT --since 2m > /tmp/audit-all.log
cat /tmp/audit-all.log

# keep exactly one line per connection
grep -m1 'client-v1.*messenger-0:2222'  /tmp/audit-all.log >  /course/14/audit.log
grep -m1 'client-v2.*messenger-0:9999'  /tmp/audit-all.log >> /course/14/audit.log
grep -m1 'messenger-0.*1.1.1.1:80'      /tmp/audit-all.log >> /course/14/audit.log
cat /course/14/audit.log
kill $PF
