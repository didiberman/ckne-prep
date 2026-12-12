# Isovalent Task A-07 – Require mutual TLS

- **Host:** `ssh ckne-taskA-07`
- **Topics:** Istio mutual TLS migration · PeerAuthentication reference

## Scenario (as given)

Istio runs in sidecar mode on this cluster. Two clients call the `ledger` Service in namespace `payments`:

- the `checkout` Deployment in namespace `checkout`, which is part of the mesh,
- the `batch-report` Deployment in namespace `legacy`, which is not.

Both clients currently get a response, because `payments` still accepts plain-text connections.

Create a `PeerAuthentication` named `require-mtls` so that every workload in namespace `payments` accepts only mutual TLS connections. Write the manifest in the Editor tab in `/root/exam/task7`, then apply it from the node.

> ⚠️ Create the policy in namespace `payments`, not mesh-wide. Do not add `batch-report` or namespace `legacy` to the mesh.

**Check your work**

```bash
kubectl -n checkout exec deploy/checkout -c client -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://ledger.payments:8080/
kubectl -n legacy exec deploy/batch-report -- curl -s -o /dev/null -w '%{http_code}\n' --max-time 4 http://ledger.payments:8080/
```

The `checkout` client should still get `200`. The `batch-report` client should get `000`, because its plain-text connection is now refused.

> ℹ️ The end of both commands was cut off in the screenshot; the lab's `ledger` Service listens on port 8080.

## Answer

`/root/exam/task7/require-mtls.yaml`:

```yaml
apiVersion: security.istio.io/v1
kind: PeerAuthentication
metadata:
  name: require-mtls
  namespace: payments
spec:
  mtls:
    mode: STRICT
```

```bash
kubectl apply -f /root/exam/task7/require-mtls.yaml
```

No `selector` = applies to every workload in `payments`. The same object in `istio-system` (the root namespace) would be mesh-wide.

### Verify

The two commands above: `200` and `000`.

### Gotchas

- `000` is curl's "no HTTP response": the sidecar resets the plain-text connection.
- The mesh client keeps working without changes: sidecars use mTLS automatically (auto mTLS) when the destination has a sidecar.
- Istio 1.32 injects `istio-proxy` as a native sidecar: it shows up under `initContainers` (with `restartPolicy: Always`), not under `containers`.
- `apiVersion` `security.istio.io/v1` (v1beta1 still works but is deprecated).
- Labelling namespace `legacy` with `istio-injection=enabled` and restarting `batch-report` would also give `200`, but the task forbids it.
