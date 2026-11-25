# Question 14 – Policy audit mode, deny policies, Hubble AUDIT flows

- **Host:** `ssh ckne4619`
- **Topics:** Deny Policies · Creating Policies from Verdicts

## Scenario (as given)

There is the `messenger` *StatefulSet* in *Namespace* `yukon-messenger` serving a main API on port `2222` and an admin API on port `9999`. The Hubble CLI is installed and the Hubble UI is available at `http://ckne4619:30014`.

1. Enable the Cilium policy audit mode for the whole cluster using `cilium upgrade`
2. Add *CiliumNetworkPolicy* resources with deny rules for:
   - *Deployment* `client-v1` in *Namespace* `yukon-client` reaching `messenger` on any port
   - *Deployment* `client-v2` in *Namespace* `yukon-client` reaching `messenger` on the admin port `9999`, any other port like `2222` must not be denied
   - *StatefulSet* `messenger` reaching the internet, cluster-internal traffic must not be denied

   Any other traffic must not be affected by your new policies.
3. Use Hubble to confirm the three denied connections and write one flow with verdict `AUDIT` for each of them into `/course/14/audit.log`

Should cause `AUDIT`:

```bash
k -n yukon-client exec deploy/client-v1 -- curl -s -m 3 messenger.yukon-messenger:2222
k -n yukon-client exec deploy/client-v2 -- curl -s -m 3 messenger.yukon-messenger:9999
k -n yukon-messenger exec sts/messenger -- curl -s -m 3 http://1.1.1.1
```

Should not cause `AUDIT` and still work:

```bash
k -n yukon-client exec deploy/client-v2 -- curl -s -m 3 messenger.yukon-messenger:2222
k -n yukon-messenger exec sts/messenger -- curl -s -m 3 client-v2.yukon-client
```

## Answer

### 1. Enable audit mode

```bash
cilium upgrade --reuse-values --set policyAuditMode=true
kubectl -n kube-system rollout status ds/cilium
```

In audit mode, deny verdicts are only **logged** as `AUDIT` – traffic still flows.

### 2. Policies

Check labels first (YAML assumes `app=<name>`): `kubectl get pods -A --show-labels | grep -E 'client|messenger'`

> ⚠️ **Trap (verified on the lab):** a policy that contains *only* deny rules still switches the selected Pod into **default-deny** for that direction. Without the fix below, DNS lookups and every other connection of `client-v1`, `client-v2` and `messenger` would also show up as `AUDIT` (`policy-verdict:none`) – i.e. "other traffic" would be affected. Add `enableDefaultDeny: {egress: false}` (or an extra allow-all rule `egress: [{toEntities: [all]}]`).

```yaml
# client-v1 -> messenger, any port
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
    egress: false          # only deny what is listed, don't default-deny the rest
  egressDeny:
  - toEndpoints:
    - matchLabels:
        app: messenger
        io.kubernetes.pod.namespace: yukon-messenger
---
# client-v2 -> messenger, only port 9999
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
# messenger -> internet (world entity = everything outside the cluster)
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
```

```bash
kubectl apply -f deny-policies.yaml
```

### 3. Generate traffic and capture the AUDIT flows

```bash
cilium hubble port-forward &
# run the three "should cause AUDIT" commands, then:
hubble observe --verdict AUDIT --since 5m
```

Write one flow per connection (client-v1→messenger:2222, client-v2→messenger:9999, messenger→1.1.1.1:80) into the file:

```bash
hubble observe --verdict AUDIT --since 5m > /course/14/audit.log
# then trim so exactly one line per connection remains (vi /course/14/audit.log)
```

## Verify

- The three AUDIT commands still return data (audit mode doesn't drop) and show up in `hubble observe --verdict AUDIT`.
- The two "should not cause AUDIT" commands do **not** appear with verdict AUDIT.

## Gotchas

- `egressDeny` (not `egress`) is the deny rule; without `toPorts` it means all ports.
- Use `toEntities: world` for "internet only" – a plain `0.0.0.0/0` CIDR would also match cluster IPs.
- `--reuse-values` keeps the existing Helm config.
- Remove duplicates from `audit.log` – exactly one flow per denied connection.
- Deny-only policies put the endpoint into default-deny → use `enableDefaultDeny: {egress: false}` (see above). Check with `hubble observe --verdict AUDIT`: you must see **only** the three expected flows, no DNS.
- AUDIT lines look like: `yukon-client/client-v1-…:41234 (ID:…) -> yukon-messenger/messenger-0:2222 (ID:…) policy-verdict:L3-Only EGRESS AUDITED (TCP Flags: SYN)`
- *(Tested on the lab: `labs/q14`.)*
