# Question 5 – WireGuard transparent encryption

- **Host:** `ssh ckne8532`
- **Topics:** WireGuard Transparent Encryption · Cilium Helm Reference

## Scenario (as given)

In *Namespace* `douro` the *Deployment* `client` runs on node `ckne8532-node1` and sends payment data every few seconds to *Deployment* `server`, which runs on node `ckne8532`. Traffic should be encrypted using WireGuard:

1. Enable Cilium transparent encryption using WireGuard. Use `cilium upgrade` or `helm upgrade` and keep all existing values
2. Use `tcpdump` to capture at least 10 packets of the **encrypted** WireGuard traffic between the two nodes on node `ckne8532` and store them in `/course/5/encrypted.pcap`

> ℹ️ The worker can be reached with `ssh ckne8532-node1` from `ckne8532`, but it shouldn't be needed for this question
>
> ℹ️ The encryption status of a node can be checked with `cilium-dbg encrypt status` inside the Cilium agent *Pod* running on that node

## Answer

### 1. Enable WireGuard (keep existing values → `--reuse-values`)

```bash
cilium upgrade --reuse-values \
  --set encryption.enabled=true \
  --set encryption.type=wireguard
# helm alternative:
# helm upgrade cilium cilium/cilium -n kube-system --reuse-values \
#   --set encryption.enabled=true --set encryption.type=wireguard
```

Roll the agents so the config is active:

```bash
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium
kubectl -n kube-system exec ds/cilium -- cilium-dbg encrypt status   # Encryption: Wireguard, peers listed
```

### 2. Capture the WireGuard packets on the node

Cilium's WireGuard listens on **UDP 51871**. Find the node's real NIC (the one with `192.168.x.x`):

```bash
ip -br addr
sudo tcpdump -i <NODE_NIC> -c 20 -w /course/5/encrypted.pcap udp port 51871
```

The client sends every few seconds, so wait until the capture ends (`-c 20` stops itself). Re-read to check:

```bash
sudo tcpdump -nn -r /course/5/encrypted.pcap | head
```

## Verify

- `cilium-dbg encrypt status` shows WireGuard with the peer node.
- The pcap contains ≥ 10 UDP packets on port 51871 (payload not readable).

## Gotchas

- Without `--reuse-values` you would wipe the existing Helm values.
- Capture on the **physical NIC**, not `cilium_wg0`/`any` – on `cilium_wg0` you'd see the *decrypted* traffic.
- `cilium-dbg encrypt status` prints `Encryption: Wireguard`, `Interface: cilium_wg0`, `Number of peers: 1`.
- `cilium upgrade` without `--version` uses the CLI's default chart version – keep the CLI and the installed version in sync.
- *(Tested on the lab: `labs/q05`.)*
