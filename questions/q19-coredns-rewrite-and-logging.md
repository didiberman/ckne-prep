# Question 19 – CoreDNS: query logging and rewrite

- **Host:** `ssh ckne8532`
- **Topics:** Customizing DNS Service · CoreDNS Plugins

## Scenario (as given)

In *Namespace* `indus` the *Deployment* `dashboard` keeps calling the hostname `legacy-api.indus`, but it fails because the actual backend *Service* is named `api`. You cannot change the `dashboard` *Deployment*, so fix this in CoreDNS:

1. Enable query logging in CoreDNS
2. Add a rewrite so that `legacy-api.indus.svc.cluster.local` resolves to *Service* `api`
3. Collect CoreDNS log lines that show the rewritten queries and write them into `/course/19/coredns.log`

> ℹ️ There is a CoreDNS template at `/course/19/corefile-snippet`

## Answer

### 1+2. Edit the Corefile

```bash
cat /course/19/corefile-snippet
kubectl -n kube-system edit cm coredns
```

In the `.:53 { ... }` block add `log` and the `rewrite` **before** the `kubernetes` plugin:

```
.:53 {
    errors
    log                                   # <- enable query logging
    health { lameduck 5s }
    ready
    rewrite stop {                        # <- rewrite query AND fix the answer name
        name regex legacy-api\.indus\.svc\.cluster\.local api.indus.svc.cluster.local
        answer name api\.indus\.svc\.cluster\.local legacy-api.indus.svc.cluster.local
    }
    kubernetes cluster.local in-addr.arpa ip6.arpa {
        pods insecure
        fallthrough in-addr.arpa ip6.arpa
        ttl 30
    }
    ...rest unchanged
}
```

A simpler form also works: `rewrite name legacy-api.indus.svc.cluster.local api.indus.svc.cluster.local` – but the `answer name` part avoids clients rejecting a reply whose name differs from the question.

Apply the change:

```bash
kubectl -n kube-system rollout restart deploy coredns
kubectl -n kube-system rollout status deploy coredns
```

### 3. Generate and collect log lines

```bash
kubectl -n indus exec deploy/dashboard -- nslookup legacy-api.indus      # or wait for dashboard's own calls
kubectl -n kube-system logs -l k8s-app=kube-dns --tail=-1 --prefix=false \
  | grep -F ' IN legacy-api.indus.svc.cluster.local. ' > /course/19/coredns.log
cat /course/19/coredns.log
```

## Verify

```bash
kubectl -n indus exec deploy/dashboard -- nslookup legacy-api.indus     # resolves to ClusterIP of Service "api"
kubectl -n indus get svc api
cat /course/19/coredns.log                                              # lines for legacy-api.indus.svc.cluster.local / api.indus...
```

## Gotchas

- The pod resolves `legacy-api.indus` through its search path → the actual query name is `legacy-api.indus.svc.cluster.local`.
- Plugin order in the Corefile doesn't matter (CoreDNS runs plugins in its compiled-in order) - putting `log`/`rewrite` right after `errors` is just tidy.
- Keep the rest of the Corefile untouched; restart (or wait for `reload`) after editing.
- Only keep relevant log lines in `coredns.log` (the rewritten queries). A plain `grep legacy-api` also catches the search-path lookups (`legacy-api.indus.indus.svc.cluster.local.`, `legacy-api.indus.cluster.local.`, … → NXDOMAIN) - match the exact name `legacy-api.indus.svc.cluster.local.`.
- A log line looks like: `[INFO] 10.244.0.214:48677 - 31597 "A IN legacy-api.indus.svc.cluster.local. udp 63 false 1232" NOERROR qr,aa,rd 145 0.0002s`
- *(Tested on the lab: `labs/q19`.)*
