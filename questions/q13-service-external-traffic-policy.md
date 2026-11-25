# Question 13 – externalTrafficPolicy and session affinity

- **Host:** `ssh ckne8532`
- **Topics:** Service · Virtual IPs and Service Proxies

## Scenario (as given)

The cluster has two nodes: `ckne8532` (`192.168.100.31`) and `ckne8532-node1` (`192.168.100.32`). There is a *Deployment* `gaming-stream` with a NodePort *Service* in *Namespace* `ganges`. Its *Pods* only run on node `ckne8532`. Streaming throughput should be improved for that *Service*:

1. External traffic arriving at a node should only be forwarded to *Pods* running on the same node, not cluster-wide
2. Connections from a particular client-IP should be passed to the same *Pod* each time, with a timeout of `3600` seconds

The NodePort can be tested from your main terminal, which is outside of the cluster:

```bash
curl 192.168.100.31:30013
curl 192.168.100.32:30013
```

> ℹ️ Test from the main terminal and not from a cluster node. On a node, Cilium already handles the NodePort traffic locally, so the traffic never arrives at the other node

## Answer

- Requirement 1 → `spec.externalTrafficPolicy: Local`
- Requirement 2 → `spec.sessionAffinity: ClientIP` + `spec.sessionAffinityConfig.clientIP.timeoutSeconds: 3600`

```bash
kubectl -n ganges get svc            # find the NodePort Service name (30013)

kubectl -n ganges patch svc <SERVICE_NAME> --type=merge -p '{
  "spec": {
    "externalTrafficPolicy": "Local",
    "sessionAffinity": "ClientIP",
    "sessionAffinityConfig": {"clientIP": {"timeoutSeconds": 3600}}
  }
}'
```

## Verify

From the **main terminal** (outside the cluster):

```bash
curl 192.168.100.31:30013     # works (node has local Pods)
curl 192.168.100.32:30013     # hangs / fails (no local Pods, traffic is NOT forwarded to the other node)
```

```bash
kubectl -n ganges get svc <SERVICE_NAME> -o yaml | grep -E 'externalTrafficPolicy|sessionAffinity|timeoutSeconds'
```

## Gotchas

- With `Local`, nodes without Pods drop NodePort traffic – that's the expected result for `.32`.
- Default affinity timeout is 10800 s, so you must set 3600 explicitly.
- `Local` also preserves the client source IP.
