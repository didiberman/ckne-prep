# Isovalent Task A-06 – NetworkPolicy: only app=client may reach server

- **Host:** `ssh ckne-taskA-06`
- **Topics:** Network Policies

## Scenario (as given)

The `server` Deployment (label `app=server`) in the `default` namespace accepts traffic from every pod in the cluster.

Create a `NetworkPolicy` so that **only** pods labelled `app=client` can reach `server`. Pods with any other label, or with no label at all, must be blocked. Select the pods by label, not by IP address. Write the manifest in the Editor tab in `/root/exam/task6`, then apply it from the node.

> ⚠️ Do not change any pod's labels.

**Check your work**

The `client` pod should still get an HTTP `200`:

```bash
kubectl exec deploy/client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://server
```

A pod labelled `app=other` and a pod with no labels should both time out:

```bash
kubectl exec deploy/other-client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://server
kubectl exec unlabeled -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://server
```

## Answer

`/root/exam/task6/server-allow-client.yaml`:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: server-allow-client
  namespace: default
spec:
  podSelector:
    matchLabels:
      app: server
  policyTypes:
  - Ingress
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: client
```

```bash
kubectl apply -f /root/exam/task6/server-allow-client.yaml
```

Selecting `app=server` in an Ingress policy makes the server Pods deny everything that is not explicitly allowed; the one `from` entry allows `app=client` Pods of the same namespace.

### Verify

The three commands above: `200`, `000`, `000`.

### Gotchas

- `podSelector` in `from` without a `namespaceSelector` means "Pods in the policy's namespace".
- `from: [{}]` or an empty `podSelector: {}` would allow every Pod in the namespace.
- No port restriction is needed; adding `ports: [{port: 8080}]` would also be fine (the policy sees the container port, not the Service port 80).
- Egress from the clients is not affected: DNS keeps working.
