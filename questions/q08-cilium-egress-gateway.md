# Question 8 – Cilium Egress Gateway

- **Host:** `ssh ckne2705`
- **Topics:** Cilium Egress Gateway · Cilium Configuration

## Scenario (as given)

A *Deployment* `exiter` is running in *Namespace* `snake`. All outbound cluster-external traffic from those *Pods* should leave the cluster with source IP `192.168.100.155` (a secondary IP that is already present on the node's `enp0s8`), routed by a Cilium egress gateway.

1. Enable the egress gateway feature in Cilium by editing *ConfigMap* `cilium-config`, ensure the change takes effect
2. Create a *CiliumEgressGatewayPolicy* named `snake-egress` that:
   - selects *Pods* with label `app=exiter` in *Namespace* `snake`
   - excludes the cluster's Pod CIDR (`10.244.0.0/16`) and Service CIDR (`10.96.0.0/12`)
   - uses the master node as gateway with `egressIP: 192.168.100.155`

> ℹ️ The Pod and Service CIDRs must be excluded, otherwise in-cluster traffic would be SNAT'd through the egress path and break

Verify by inspecting Cilium's egress-gateway BPF map on the node with `cilium-dbg bpf egress list` inside the Cilium agent *Pod*.

> ℹ️ There is a *CiliumEgressGatewayPolicy* template with placeholders at `/course/8/egress-policy.yaml`

## Answer

### 1. Enable the feature

```bash
kubectl -n kube-system edit cm cilium-config
```

Add/set:

```yaml
data:
  enable-egress-gateway: "true"
```

> ⚠️ In Cilium 1.20 the key is **`enable-egress-gateway`** (Helm `egressGateway.enabled`). The older `enable-ipv4-egress-gateway` is ignored: the `CiliumEgressGatewayPolicy` CRD is never registered (`no matches for kind "CiliumEgressGatewayPolicy"`) and `cilium-dbg bpf egress list` says `Cannot find egress gateway bpf maps`. If unsure, compare with `helm template ... --set egressGateway.enabled=true`.

(Egress gateway also needs `kube-proxy-replacement: "true"` and `enable-bpf-masquerade: "true"` – check they are already set; if not, set them too.)

Restart so it takes effect:

```bash
kubectl -n kube-system rollout restart deploy/cilium-operator
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium
```

### 2. The policy (fill the template `/course/8/egress-policy.yaml`)

```yaml
apiVersion: cilium.io/v2
kind: CiliumEgressGatewayPolicy
metadata:
  name: snake-egress
spec:
  selectors:
  - podSelector:
      matchLabels:
        app: exiter
        io.kubernetes.pod.namespace: snake
  destinationCIDRs:
  - 0.0.0.0/0
  excludedCIDRs:
  - 10.244.0.0/16
  - 10.96.0.0/12
  egressGateway:
    nodeSelector:
      matchLabels:
        node-role.kubernetes.io/control-plane: ""   # the master node (ckne2705)
    egressIP: 192.168.100.155
```

```bash
kubectl apply -f /course/8/egress-policy.yaml
```

## Verify

```bash
kubectl -n kube-system get pods -l k8s-app=cilium -o wide          # pick the agent on the master node
kubectl -n kube-system exec <cilium-agent-on-master> -- cilium-dbg bpf egress list
# Source IP      Destination CIDR   Egress IP         Gateway IP       Egress Ifindex
# 10.244.0.152   10.96.0.0/12       192.168.100.155   Excluded CIDR    0
# 10.244.0.152   10.244.0.0/16      192.168.100.155   Excluded CIDR    0
# 10.244.0.152   0.0.0.0/0          192.168.100.155   192.168.100.31   0
# (one block per exiter Pod in snake - none for Pods in other namespaces)
```

## Gotchas

- Pod selector needs `io.kubernetes.pod.namespace: snake` to be limited to that namespace.
- Operator **and** agents must restart after changing `cilium-config`.
- Excluded CIDRs keep in-cluster traffic out of the egress path.
- The CRD only exists once the operator restarted with the feature enabled - apply the policy after the restart.
- *(Tested on the lab: `labs/q08`.)*
