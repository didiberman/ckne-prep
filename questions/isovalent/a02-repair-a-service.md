# Isovalent Task A-02 – Repair a Service

- **Host:** `ssh ckne-taskA-02`
- **Topics:** Service · Debug Services

## Scenario (as given)

The `web` Deployment in the `default` namespace is running and healthy, and its pods are listed as endpoints of the `web` Service. Even so, every request that other pods send to the Service fails.

Fix the Service so that in-cluster clients reach the `web` pods.

> ⚠️ Do not change the `web` Deployment.

**Check your work**

A test client in the cluster should get an HTTP `200` from the Service:

```bash
kubectl exec deploy/test-client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 http://web
```

## Answer

Endpoints listed = the **selector** is right. Requests still fail = the **port** is wrong: the Service's `targetPort` must match what the container listens on.

```bash
kubectl get svc web -o yaml | grep -A4 ports
kubectl get endpointslice -l kubernetes.io/service-name=web     # Pods on port 80
kubectl get deploy web -o jsonpath='{.spec.template.spec.containers[0].ports}'   # containerPort 8080 "http"
```

Fix `targetPort` (keep `port: 80`, clients call `http://web`):

```bash
kubectl patch svc web --type=json -p '[{"op":"replace","path":"/spec/ports/0/targetPort","value":8080}]'
# or: kubectl edit svc web   ->  targetPort: 8080   (or the port name: http)
```

### Verify

```bash
kubectl get endpointslice -l kubernetes.io/service-name=web      # now :8080
kubectl exec deploy/test-client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 5 http://web
```

### Gotchas

- `port` = what clients use, `targetPort` = what the Pod listens on. Only the latter is wrong here.
- A named `targetPort` (`http`) survives later container port changes. A name that no container defines would drop the Pods from the endpoints instead.
- Test the Pod directly to prove it: `curl <pod-ip>:8080` answers, `:80` is refused.
