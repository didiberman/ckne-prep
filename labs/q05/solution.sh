#!/usr/bin/env bash
# Q5 - Solution: WireGuard transparent encryption
# Run on: ckne8532
set -e

# Step 1 - Enable WireGuard, keeping all existing Helm values (--reuse-values!)
cilium upgrade --reuse-values \
  --set encryption.enabled=true \
  --set encryption.type=wireguard

# Restart the agents so they pick up the new config, then check the status
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium
sleep 20
kubectl -n kube-system exec ds/cilium -- cilium-dbg encrypt status     # Wireguard, Peers: 1

# Step 2 - Capture encrypted traffic on the node's real NIC (enp0s8 = 192.168.100.x).
#   Cilium's WireGuard uses UDP port 51871. Don't capture on cilium_wg0 - that's the
#   decrypted side.
ip -br addr show enp0s8
tcpdump -i enp0s8 -c 20 -w /course/5/encrypted.pcap udp port 51871

# Check: packets between the two node IPs, payload not readable
tcpdump -nn -r /course/5/encrypted.pcap | head -5
