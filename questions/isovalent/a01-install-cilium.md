# Isovalent Task A-01 – Install Cilium

- **Host:** `ssh ckne-taskA-01`
- **Topics:** Cilium installation using Helm · Cluster-pool IPAM

## Scenario (as given)

This cluster has two nodes, `ckne1-control-plane` and `ckne1-worker`, and no CNI plugin. Both nodes are `NotReady`, and the `echo` and `probe` workloads in the `default` namespace are stuck in `Pending`.

Install Cilium `1.20.4` with **cluster-pool IPAM**, so that pods get their addresses from `10.200.0.0/16` and each node is allocated its own `/24` from that range. The `cilium` CLI and `helm` are available on the node.

**Check your work**

Both nodes should be `Ready`, and the pods should have addresses in `10.200.0.0/16`:

```bash
kubectl get nodes
kubectl get pods -o wide
```

The `probe` pod runs on the worker and the `echo` pod on the control plane. This request should print `ok`:

```bash
kubectl exec deploy/probe -- curl -s --max-time 5 http://echo:8080
```

## Answer

Cluster-pool IPAM: the Cilium operator carves per-node `/24`s out of `clusterPoolIPv4PodCIDRList` and writes them to each `CiliumNode` (`.spec.ipam.podCIDRs`). The Kubernetes node `podCIDR` is not used.

```bash
helm repo add cilium https://helm.cilium.io/   # already added in the lab
helm install cilium cilium/cilium --version 1.20.4 \
  --namespace kube-system \
  --set ipam.mode=cluster-pool \
  --set ipam.operator.clusterPoolIPv4PodCIDRList=10.200.0.0/16 \
  --set ipam.operator.clusterPoolIPv4MaskSize=24

cilium status --wait
```

The same with the CLI: `cilium install --version 1.20.4 --set ipam.mode=cluster-pool --set ipam.operator.clusterPoolIPv4PodCIDRList=10.200.0.0/16 --set ipam.operator.clusterPoolIPv4MaskSize=24`.

kube-proxy is running in this cluster, so no `kubeProxyReplacement` / `k8sServiceHost` settings are needed.

### Verify

```bash
kubectl get nodes
kubectl get ciliumnodes -o custom-columns=NODE:.metadata.name,PODCIDRS:.spec.ipam.podCIDRs
kubectl -n kube-system get cm cilium-config -o yaml | grep -E 'ipam|cluster-pool'
kubectl get pods -o wide
kubectl exec deploy/probe -- curl -s --max-time 5 http://echo:8080
```

### Gotchas

- `clusterPoolIPv4PodCIDRList` is a **list**: with `--set` a single value works; in a values file write it as a YAML list.
- The mask size is the per-node block (`24`), not the pool size.
- Changing the pool after install does not re-address existing nodes: get it right the first time (otherwise uninstall, delete the `CiliumNode` objects, reinstall).
- Pods that started before Cilium (e.g. CoreDNS on another CNI) keep their old IPs until restarted. Here nothing could start before, so every Pod gets a `10.200.x.x` address.
