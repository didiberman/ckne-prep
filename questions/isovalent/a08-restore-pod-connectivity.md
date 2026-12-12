# Isovalent Task A-08 – Restore pod connectivity

- **Host:** `ssh ckne-taskA-08`
- **Topics:** iptables(8) · tcpdump(1)

## Scenario (as given)

The `client` pod cannot reach the `backend` Service on port `8080`: every request times out. The pods and the Service are healthy. When you call the `backend` pod's IP address from the node itself, it answers `ok`, but the same request from the `client` pod times out.

This cluster has a single node, so traffic between the two pods never leaves it. Use Linux networking tools on the node (`tcpdump` is installed) to find what drops that traffic, and remove the cause.

The `client` pod retries the request every two seconds, so you can watch its traffic with `tcpdump` without running anything else. Compare what reaches the node with what reaches the `backend` pod.

> ⚠️ Remove the cause rather than adding rules to work around it. Do not modify the pods or the Service.

**Check your work**

```bash
kubectl exec deploy/client -- curl -s --max-time 5 backend:8080
```

The output should be `ok`.

## Answer

1. The SYNs arrive on the node, but never in the backend Pod:

```bash
ip -br link show type bridge                    # cni0: the pods' bridge
CLIENT=$(kubectl get pod -l app=client -o jsonpath='{.items[0].status.podIP}')
tcpdump -ni cni0 "src host $CLIENT and tcp port 8080"   # SYN, SYN, SYN ... retransmitted, never answered
PID=$(crictl inspect $(crictl ps -q --name backend) | jq .info.pid)
nsenter -t $PID -n tcpdump -ni eth0 'tcp port 8080'   # nothing
```

2. Pod → Pod (via the Service's DNAT) is **routed** through the node, so it passes the iptables **FORWARD** chain. Node → Pod goes through OUTPUT, which is why the node's curl works.

```bash
iptables -L FORWARD -n -v --line-numbers        # first rule jumps to SEC-HARDENING, counters rising
iptables -S SEC-HARDENING
# -A SEC-HARDENING -s 10.244.0.0/24 -d 10.244.0.0/24 -p tcp -m tcp --dport 8080 -j DROP
```

3. Remove it (no extra ACCEPT rules):

```bash
iptables -D FORWARD -j SEC-HARDENING
iptables -F SEC-HARDENING
iptables -X SEC-HARDENING
```

### Verify

```bash
kubectl exec deploy/client -- curl -s --max-time 5 backend:8080      # ok
```

### Gotchas

- Filter `tcpdump` on the client's IP: the kubelet's health probe of CoreDNS also uses port 8080 and looks like working traffic.
- Watch the counters: `iptables -L -n -v` (or `-Z` to zero them, then look again) shows which rule eats the packets.
- `iptables -D FORWARD 1` deletes by position; check the number first.
- With Cilium (eBPF host routing) pod-to-pod traffic would bypass iptables completely. This lab uses the plain `bridge` CNI + kube-proxy, so netfilter sees it.
