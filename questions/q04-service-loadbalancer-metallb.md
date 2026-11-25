# Question 4 – Fix targetPort, scale, LoadBalancer without NodePort (MetalLB)

- **Host:** `ssh ckne2705`
- **Topics:** Service · MetalLB Usage

## Scenario (as given)

For app `req-multiple` in *Namespace* `thames`:

1. Fix the `targetPort` of *Service* `req-multiple` so it correctly forwards traffic to the *Pods*
2. Scale the *Deployment* up to 3 replicas
3. Convert *Service* `req-multiple` to type `LoadBalancer` and ensure the *Service* does not get any NodePort assigned
4. *Service* should be reachable via LoadBalancer IP

> ℹ️ MetalLB is installed to assign IP addresses to LoadBalancer *Services*

## Answer

### 1. Find the real container port

```bash
kubectl -n thames get deploy req-multiple -o jsonpath='{.spec.template.spec.containers[*].ports}'
kubectl -n thames get svc req-multiple -o yaml
```

Alternatively `kubectl -n thames exec deploy/req-multiple -- ss -tlnp` / check the image's listen port.

### 2. Scale

```bash
kubectl -n thames scale deploy req-multiple --replicas=3
```

### 3. Convert the Service

`allocateLoadBalancerNodePorts: false` tells Kubernetes not to allocate NodePorts for a LoadBalancer Service (MetalLB doesn't need them).

```bash
kubectl -n thames get svc req-multiple -o yaml > svc.yaml
vi svc.yaml
```

Edit to (keep the existing `port`; set `targetPort` to the real port; **remove any `nodePort:` line**):

```yaml
spec:
  type: LoadBalancer
  allocateLoadBalancerNodePorts: false
  ports:
  - port: 80            # keep whatever it was
    protocol: TCP
    targetPort: <REAL_CONTAINER_PORT>
```

```bash
kubectl replace -f svc.yaml
```

If the NodePort sticks around (see Verify), delete and recreate the Service from the edited YAML instead:

```bash
kubectl -n thames delete svc req-multiple && kubectl apply -f svc.yaml
```

## Verify

```bash
kubectl -n thames get svc req-multiple      # TYPE LoadBalancer, EXTERNAL-IP from MetalLB, PORT(S) like 80/TCP (no 80:3xxxx)
kubectl -n thames get pods                  # 3 replicas Running
curl http://<EXTERNAL-IP>:<port>
```

## Gotchas

- The PORT(S) column must read `80/TCP`, **not** `80:31234/TCP`.
- The field is **`allocateLoadBalancerNodePorts`** (plural). A misspelled field is silently dropped by `kubectl patch`/`apply` (only a warning) and you get a NodePort anyway.
- If a NodePort was already allocated, setting the field to `false` does not remove it – also drop the `nodePort:` from the port (e.g. merge-patch the whole `ports:` list without it).
- *(Tested on the lab: `labs/q04`.)*
- Strip `resourceVersion`, `uid`, `status` etc. from the exported YAML if you `apply` after delete.
