# Isovalent Task A-05 – Fix a CiliumEgressGatewayPolicy

- **Host:** `ssh ckne-taskA-05`
- **Topics:** Cilium Egress Gateway

## Scenario (as given)

This two-node cluster runs Cilium with the egress gateway feature enabled. In namespace `billing`, the `invoice-sender` pod calls an external invoicing API at `172.18.250.10` on port `8000`.

The API's firewall only accepts requests from the approved source IP `172.18.250.42`. That address is configured on the `net0` interface of the node labelled `role=egress`, which is the node you connect to. The existing `CiliumEgressGatewayPolicy` named `billing-egress` is meant to send this traffic through that address, yet the API rejects every request from `invoice-sender`.

Find out why, and fix the policy.

> ⚠️ Fix the existing `billing-egress` policy, and keep its destination limited to the API's address. Do not change the `invoice-sender` Deployment, the node labels or the node's network configuration.

**Check your work**

```bash
kubectl -n billing exec deploy/invoice-sender -- curl -s --max-time 5 http://172.18.250.10:8000
```

The API should answer `Access granted`.

## Answer

1. Ask the API and Cilium what they see:

```bash
kubectl -n billing exec deploy/invoice-sender -- curl -s http://172.18.250.10:8000
#   Access denied: 172.18.250.2 is not the approved source IP
kubectl get ciliumegressgatewaypolicy billing-egress -o yaml
kubectl -n kube-system exec <cilium pod on this node> -- cilium-dbg bpf egress list
#   Source IP   Destination CIDR    Egress IP      Gateway IP
#   10.244.1.x  172.18.250.10/32    172.18.250.2   192.168.100.31
ip -4 addr show net0
#   inet 172.18.250.2/24 ...            <- primary
#   inet 172.18.250.42/24 ... secondary <- the approved one
```

Selector, destination and gateway node are all right. The policy says `egressGateway.interface: net0`, and **`interface` means "the first IPv4 address of that interface"**: `172.18.250.2`.

2. Name the address instead:

```bash
kubectl edit ciliumegressgatewaypolicy billing-egress
```

```yaml
  egressGateway:
    nodeSelector:
      matchLabels:
        role: egress
    egressIP: 172.18.250.42      # instead of  interface: net0
```

### Verify

```bash
kubectl -n kube-system exec <cilium pod> -- cilium-dbg bpf egress list   # Egress IP 172.18.250.42
kubectl -n billing exec deploy/invoice-sender -- curl -s --max-time 5 http://172.18.250.10:8000   # Access granted
```

### Gotchas

- `egressIP` must already be configured on an interface of the gateway node; Cilium does not add it.
- Other ways the same symptom appears: a `podSelector` that misses the Pods (no row in `bpf egress list`, the traffic leaves with the node IP) or a `nodeSelector` that matches no node (Gateway IP `0.0.0.0`, traffic dropped: a timeout rather than a rejection).
- Don't "fix" it by widening `destinationCIDRs`: the task says to keep it at the API's `/32`.
- Lab note: the "external" network is simulated on the node: `net0` and the API (network namespace `api`) are macvlans on a dummy interface, and Cilium is attached to `net0`.
