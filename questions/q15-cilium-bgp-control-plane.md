# Question 15 – Cilium BGP Control Plane

- **Host:** `ssh ckne5291`
- **Topics:** BGP Control Plane Resources · LoadBalancer IP Address Management

## Scenario (as given)

The LoadBalancer *Services* in *Namespace* `tiber` have IPs from Cilium, but the data center network can't reach them. The Cilium BGP Control Plane is already enabled. Fill in the `___` sections of the three templates in `/course/15/` and create the resources, no others are needed:

1. Node `ckne5291` should peer with the router at `10.10.0.2` (ASN `65000`) using ASN `65001`
2. Only announce the LoadBalancer IPs of *Services* with label `exposure: external`, nothing else

Check the BGP setup on the cluster and on the router with:

```bash
cilium bgp peers
cilium bgp routes advertised ipv4 unicast
sudo podman exec router vtysh -c "show ip bgp"
```

> ℹ️ The router runs as Podman container `router` on node `ckne5291`, the node has IP `10.10.0.1` in the router network. The router and its configuration shouldn't be changed

### Diagram (from the lab)

![Q15 diagram: CiliumBGPClusterConfig, PeerConfig, Advertisement, Service, IPPool and the FRR router](../images/q15-bgp-control-plane.png)

## Answer

Fill the blanks in the three templates in `/course/15/` (keep the template's names/labels where they are already given). The resulting content:

```yaml
apiVersion: cilium.io/v2
kind: CiliumBGPClusterConfig
metadata:
  name: bgp-cluster
spec:
  nodeSelector:
    matchLabels:
      kubernetes.io/hostname: ckne5291
  bgpInstances:
  - name: instance-65001
    localASN: 65001
    peers:
    - name: router
      peerAddress: 10.10.0.2
      peerASN: 65000
      peerConfigRef:
        name: bgp-peer           # must equal the PeerConfig name
---
apiVersion: cilium.io/v2
kind: CiliumBGPPeerConfig
metadata:
  name: bgp-peer
spec:
  families:
  - afi: ipv4
    safi: unicast
    advertisements:
      matchLabels:
        advertise: bgp           # must equal the label on the Advertisement
---
apiVersion: cilium.io/v2
kind: CiliumBGPAdvertisement
metadata:
  name: lb-advertisement
  labels:
    advertise: bgp
spec:
  advertisements:
  - advertisementType: Service
    service:
      addresses:
      - LoadBalancerIP
    selector:                    # only Services labelled exposure=external
      matchLabels:
        exposure: external
```

```bash
kubectl apply -f /course/15/        # or the three files individually
```

## Verify

```bash
cilium bgp peers                                   # session to 10.10.0.2 -> established
cilium bgp routes advertised ipv4 unicast          # only IPs of Services with exposure=external
sudo podman exec router vtysh -c "show ip bgp"     # router learned those routes via 10.10.0.1
kubectl -n tiber get svc --show-labels
```

## Gotchas

- The chain of references must match: ClusterConfig `peerConfigRef.name` → PeerConfig `metadata.name`; PeerConfig `advertisements.matchLabels` → Advertisement `metadata.labels`.
- Service selector must be specific (`exposure: external`) – don't use a catch-all selector or all LB IPs get announced.
- `peerASN` is the router's (65000), `localASN` is ours (65001). Don't touch the router.
- Expected `cilium bgp peers` line: `ckne5291   65001   65000   10.10.0.2   established   …   ipv4/unicast   2   2` (2 = the two exposure=external Services).
- *(Tested on the lab: `labs/q15`, FRR 10.7 router in podman.)*
