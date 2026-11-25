# Q5 verification (runs on ckne8532)
source /etc/ckne/env
PCAP=/course/5/encrypted.pcap
WG="udp port 51871 and host 192.168.100.31 and host 192.168.100.32"

cm_wg() { [[ $(kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.enable-wireguard}') == true ]]; }
helm_wg() { helm get values cilium -n kube-system -o json | jq -e '.encryption.enabled == true and .encryption.type == "wireguard"'; }
helm_kept() { helm get values cilium -n kube-system -o json | jq -e '.kubeProxyReplacement == true and .ipam.mode == "cluster-pool" and .MTU == 1450 and (.devices | length) == 2 and .bpf.masquerade == true'; }
agents_wg() {
  local p out
  for p in $(kubectl -n kube-system get pods -l k8s-app=cilium -o name); do
    out=$(kubectl -n kube-system exec "$p" -c cilium-agent -- cilium-dbg encrypt status)
    echo "$p: $(tr '\n' ' ' <<<"$out")"
    grep -qi 'wireguard' <<<"$out" && grep -Eiq 'peers?: *1' <<<"$out" || return 1
  done
}
plaintext_only_on_wg() {
  # payment data must be visible on cilium_wg0 (decrypted side) but never on the physical NIC
  local wg nic
  wg=$(timeout 12 tcpdump -i cilium_wg0 -nn -A -c 400 2>/dev/null | grep -c '4111-1111' || true)
  nic=$(timeout 12 tcpdump -i enp0s8 -nn -A -c 400 2>/dev/null | grep -c '4111-1111' || true)
  echo "plaintext hits: cilium_wg0=$wg enp0s8=$nic"
  ((wg > 0 && nic == 0))
}
pcap_valid() { tcpdump -nn -r "$PCAP" -c 1 >/dev/null 2>&1; }
pcap_wg_count() {
  local n
  n=$(tcpdump -nn -r "$PCAP" "$WG" 2>/dev/null | wc -l)
  echo "WireGuard packets between the two nodes: $n"
  ((n >= 10))
}
pcap_mostly_wg() {
  local all wg
  all=$(tcpdump -nn -r "$PCAP" 2>/dev/null | wc -l)
  wg=$(tcpdump -nn -r "$PCAP" "udp port 51871" 2>/dev/null | wc -l)
  echo "total=$all wireguard=$wg"
  ((all > 0 && wg * 10 >= all * 9))
}
pcap_no_plaintext() { ! tcpdump -nn -A -r "$PCAP" 2>/dev/null | grep -q '4111-1111'; }

section "1. WireGuard transparent encryption"
check "cilium-config: enable-wireguard=true" cm_wg
check "Helm release: encryption.enabled=true, type=wireguard" helm_wg
check "Helm release kept all existing values" helm_kept
check "every agent reports WireGuard with 1 peer" agents_wg
check "client -> server still works" 'kubectl -n douro exec deploy/client -- curl -s -m 3 -o /dev/null -w "%{http_code}" http://server.douro | grep -q 200'
check "payment data is encrypted on the wire (plaintext only inside cilium_wg0)" plaintext_only_on_wg

section "2. Capture $PCAP"
check "file exists and is a valid pcap" pcap_valid
check ">= 10 WireGuard (UDP 51871) packets between 192.168.100.31 and .32" pcap_wg_count
check "capture is the encrypted traffic (>=90% WireGuard packets)" pcap_mostly_wg
check "capture contains no plaintext payment data" pcap_no_plaintext
summary
