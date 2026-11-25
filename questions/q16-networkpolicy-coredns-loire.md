# Question 16 – NetworkPolicy for a team CoreDNS

- **Host:** `ssh ckne5291`
- **Topics:** Network Policies · Customizing DNS Service

## Scenario (as given)

Team Loire runs their own CoreDNS instance in *Namespace* `loire-dns`. It resolves internal names like `db.loire.internal` and the *Pods* in *Namespaces* `loire-monitoring` and `loire-app` use it as their DNS server. Team Loire scrapes CoreDNS metrics using *Deployment* `dns-scraper` in *Namespace* `loire-monitoring`.

Create a *NetworkPolicy* `coredns` in *Namespace* `loire-dns` for the CoreDNS *Pods*:

1. DNS on port `53` (TCP and UDP) is only reachable from *Pods* in *Namespaces* `loire-monitoring` and `loire-app`
2. Metrics port `9153` is only reachable from *Deployment* `dns-scraper` in *Namespace* `loire-monitoring`
3. All other incoming traffic to the CoreDNS *Pods* is denied

You can test DNS resolution through the Loire CoreDNS like this:

```bash
k -n loire-app exec deploy/api -- nslookup db.loire.internal
```

> ℹ️ DNS resolution needs to keep working for all *Pods* in `loire-monitoring` and `loire-app` at all times

## Answer

Look up the real labels first:

```bash
kubectl -n loire-dns get pods --show-labels                       # CoreDNS pod labels
kubectl -n loire-monitoring get pods --show-labels                # dns-scraper pod labels
```

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: coredns
  namespace: loire-dns
spec:
  podSelector:
    matchLabels:
      k8s-app: kube-dns              # <- use the CoreDNS pod label from above
  policyTypes: [Ingress]
  ingress:
  # DNS from both namespaces (two separate "from" items = OR)
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-monitoring
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-app
    ports:
    - {protocol: UDP, port: 53}
    - {protocol: TCP, port: 53}
  # metrics only from dns-scraper (namespace AND pod = one item)
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-monitoring
      podSelector:
        matchLabels:
          app: dns-scraper           # <- scraper pod label
    ports:
    - {protocol: TCP, port: 9153}
```

```bash
kubectl apply -f coredns-netpol.yaml
```

Only `Ingress` is listed in `policyTypes`, so CoreDNS egress (upstream lookups etc.) is untouched. Anything not listed (e.g. other namespaces, port 9153 from other Pods) is denied.

## Verify

```bash
kubectl -n loire-app exec deploy/api -- nslookup db.loire.internal         # works
# from any Pod in loire-monitoring: nslookup works
# metrics: only dns-scraper can reach <coredns-ip>:9153; other pods in loire-monitoring time out
```

## Gotchas

- Same list item with `namespaceSelector` + `podSelector` = **AND**; separate items = **OR**.
- Port 9153 must **not** be open to everyone in `loire-monitoring`, only to `dns-scraper`.
- Open both TCP and UDP for 53.
