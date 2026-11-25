# Question 1 – Per-Service load balancing algorithm (Maglev)

- **Host:** `ssh ckne1074`
- **Topics:** Kubernetes Without kube-proxy · Cilium Helm Reference

## Scenario (as given)

The cluster uses Cilium as its CNI with BPF-based kube-proxy replacement enabled. There is a *Deployment* `backend` with a NodePort *Service* `backend-svc` in *Namespace* `rhine`.

Cilium was installed using Helm values, the currently used ones are available at `/course/1/values.yaml`.

1. Enable the Cilium per-*Service* load balancing algorithm annotation feature
   - Add the changes to `/course/1/values.yaml`
   - Apply the file to the existing Cilium installation
2. Configure *Service* `backend-svc` to use the `maglev` (consistent hashing) load balancing algorithm

Ensure the Cilium agents are running with the new configuration and the *Service* is using `maglev`.

> ℹ️ The Helm values can be applied using `cilium upgrade` or `helm upgrade`
>
> ℹ️ BPF state can be inspected inside the Cilium agent *Pod* with `cilium-dbg service list` and `cilium-dbg bpf lb maglev list`

## Answer

**Idea:** Cilium normally uses one global LB algorithm. The Helm value `bpf.lbAlgorithmAnnotation` (Cilium 1.20; older docs/blogs call it `loadBalancer.algorithmAnnotation` – that key is silently ignored now) lets each Service choose its own via the annotation `service.cilium.io/lb-algorithm`.

### 1. Edit the values file

```bash
ssh ckne1074
sudo vi /course/1/values.yaml      # (or vim/nano)
```

The file already has a `bpf:` block – add the key **inside it** (a second top-level `bpf:` key would be a duplicate):

```yaml
bpf:
  lbAlgorithmAnnotation: true
  masquerade: true
```

### 2. Apply to the existing installation

```bash
helm upgrade cilium cilium/cilium -n kube-system --version <installed version> -f /course/1/values.yaml
# or: cilium upgrade -f /course/1/values.yaml
kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.bpf-lb-algorithm-annotation}'   # -> true
```

Make sure the agents pick up the new config:

```bash
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium
```

### 3. Annotate the Service

```bash
kubectl -n rhine annotate svc backend-svc service.cilium.io/lb-algorithm=maglev
```

## Verify

```bash
kubectl -n kube-system exec ds/cilium -- cilium-dbg service list        # note the ID of backend-svc's ClusterIP frontend
kubectl -n kube-system exec ds/cilium -- cilium-dbg bpf lb maglev list  # a lookup table "[<ID>]/v4" exists for it
kubectl -n rhine get svc backend-svc -o yaml | grep lb-algorithm
```

## Gotchas

- Only changing the annotation without enabling `algorithmAnnotation` does nothing.
- Agents must be restarted/rolled after the upgrade, otherwise they run with the old config (verified: no maglev table appears until the restart).
- `cilium-dbg service list` has no "algorithm" column in 1.20 – use `cilium-dbg bpf lb maglev list` (or `cilium-dbg shell -- db/show services`, flag `ExplicitLBAlgorithm=maglev`).
- The wildcard NodePort frontend `0.0.0.0:<port>` is non-routable and has no maglev table; the per-device NodePort frontends and the ClusterIP do.
- *(Tested on the lab: `labs/q01`.)*
