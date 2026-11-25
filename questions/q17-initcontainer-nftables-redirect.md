# Question 17 – initContainer with nftables NAT redirect

- **Host:** `ssh ckne2705`
- **Topics:** Init Containers · nftables NAT

## Scenario (as given)

*Deployment* `proxy-app` in *Namespace* `danube` is running nginx on port `80`. *Service* `proxy-svc` receives traffic on port `1234` and forwards to port `8080`, so it cannot reach nginx.

1. Add an *initContainer* to the *Deployment*. It should use image `alpine` and install `nftables` via `apk`
2. It should redirect incoming TCP traffic on port `8080` to port `80` (needs Linux capability to modify network rules)
3. Verify the connection on the *Service* via port `1234` works afterwards

> ℹ️ There are `nftables` rules that can be used at `/course/17/nft_rules` with placeholders `FROM_PORT` and `TO_PORT` that need to be replaced with the correct port numbers

## Answer

**Idea:** All containers in a Pod share one network namespace, so NAT rules created by an init container stay active for nginx. The init container needs `NET_ADMIN`. We redirect `8080 → 80` in the `prerouting` NAT hook.

### 1. Render the rules (FROM_PORT=8080, TO_PORT=80)

```bash
cat /course/17/nft_rules            # look at the template
sed -e 's/FROM_PORT/8080/' -e 's/TO_PORT/80/' /course/17/nft_rules > /tmp/nft_rules
cat /tmp/nft_rules                  # should be roughly: tcp dport 8080 redirect to :80
```

The Pod can't read host files, so ship the rules as a ConfigMap:

```bash
kubectl -n danube create configmap nft-rules --from-file=nft_rules=/tmp/nft_rules
```

### 2. Patch the Deployment

```bash
kubectl -n danube edit deploy proxy-app
```

```yaml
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
      # (keep existing containers: / volumes: entries)
```

*(Without a ConfigMap you can inline the rule instead, if the template is the usual one:*

```sh
nft add table ip nat
nft 'add chain ip nat prerouting { type nat hook prerouting priority -100; }'
nft add rule ip nat prerouting tcp dport 8080 redirect to :80
```
*)*

### 3. Verify through the Service

```bash
kubectl -n danube rollout status deploy proxy-app
kubectl -n danube logs deploy/proxy-app -c nft-redirect        # shows the ruleset
kubectl -n danube run tmp --rm -it --restart=Never --image=curlimages/curl -- curl -m 3 proxy-svc.danube:1234
# -> nginx welcome page
```

## Gotchas

- Only `NET_ADMIN` is needed – no `privileged`.
- It must be an **initContainer** (runs once, rules live in the Pod's netns and persist).
- Replace *both* placeholders: `FROM_PORT=8080`, `TO_PORT=80`.
