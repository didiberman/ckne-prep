# Question 2 – Additional NetworkPolicies in a locked-down Namespace

- **Host:** `ssh ckne8532`
- **Topics:** Network Policies · Declare Network Policy

## Scenario (as given)

*Namespace* `congo-payments` is completely locked down by an existing *NetworkPolicy* which should not be changed.

Create one or multiple additional policies (native or Cilium) in *Namespace* `congo-payments`:

1. *Deployment* `payments` can resolve DNS using the cluster-internal CoreDNS
2. *Deployment* `payments` can reach *StatefulSet* `database` on TCP port `5432`
3. *Deployment* `checkout` in *Namespace* `congo-checkout` can reach *Deployment* `payments` on TCP port `8080`
4. *Deployment* `analytics` in *Namespace* `congo-analytics` can reach *Deployment* `payments` on TCP port `9090`

These connections should work afterwards and can be tested like this:

```bash
k -n congo-payments exec deploy/payments -- nslookup kubernetes.default.svc.cluster.local
k -n congo-payments exec deploy/payments -- curl -s -m 3 database.congo-payments:5432
k -n congo-checkout exec deploy/checkout -- curl -s -m 3 payments.congo-payments:8080
k -n congo-analytics exec deploy/analytics -- curl -s -m 3 payments.congo-payments:9090
```

> ℹ️ Only create policies in *Namespace* `congo-payments`, the other *Namespaces* should not be changed

## Answer

**Idea:** The existing policy denies everything (ingress **and** egress) for all Pods. So every connection needs **both ends** opened:

| Connection | Needs |
|---|---|
| payments → CoreDNS | egress on `payments` |
| payments → database:5432 | egress on `payments` **and** ingress on `database` |
| checkout → payments:8080 | ingress on `payments` (checkout's own namespace is not locked) |
| analytics → payments:9090 | ingress on `payments` |

First check the real labels – the YAML below assumes `app=<name>`:

```bash
kubectl -n congo-payments get pods --show-labels
kubectl -n kube-system get pods --show-labels | grep dns     # k8s-app=kube-dns
```

```yaml
# 1) payments egress: DNS + database
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: payments-egress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: payments
  policyTypes: [Egress]
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: kube-system
      podSelector:
        matchLabels:
          k8s-app: kube-dns
    ports:
    - {protocol: UDP, port: 53}
    - {protocol: TCP, port: 53}
  - to:
    - podSelector:
        matchLabels:
          app: database
    ports:
    - {protocol: TCP, port: 5432}
---
# 2) database ingress from payments
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: database-ingress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: database
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: payments
    ports:
    - {protocol: TCP, port: 5432}
---
# 3) payments ingress from checkout (8080) and analytics (9090)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: payments-ingress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: payments
  policyTypes: [Ingress]
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: congo-checkout
      podSelector:
        matchLabels:
          app: checkout
    ports:
    - {protocol: TCP, port: 8080}
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: congo-analytics
      podSelector:
        matchLabels:
          app: analytics
    ports:
    - {protocol: TCP, port: 9090}
```

```bash
kubectl apply -f policies.yaml
```

## Verify

Run the four test commands from the scenario – all must succeed.

## Gotchas

- `namespaceSelector` and `podSelector` in the **same** list item = AND. In separate items = OR.
- Forgetting the `database` **ingress** rule is the classic miss (payments egress alone is not enough).
- Don't touch the existing deny-all policy or other namespaces.
