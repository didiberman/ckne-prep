# Q15 verification (runs on ckne5291)
count() { kubectl get "$1" -o json | jq '.items | length'; }
exactly_one() { local n; n=$(count "$1"); echo "$1: $n"; [[ $n == 1 ]]; }
lbips() { kubectl -n tiber get svc -o json | jq -r --arg sel "$1" '.items[] | select((.metadata.labels.exposure // "none") == $sel) | .status.loadBalancer.ingress[0].ip + "/32"' | sort; }
router_routes() { podman exec router vtysh -c "show ip bgp json" | jq -r '.routes | keys[]' | sort; }
established() {
  podman exec router vtysh -c "show bgp summary json" | jq -e '.ipv4Unicast.peers["10.10.0.1"] | .state == "Established" and .remoteAs == 65001'
}
cilium_peer() {
  local out
  out=$(cilium bgp peers 2>&1); echo "$out"
  grep -w 65001 <<<"$out" | grep -w 65000 | grep -F 10.10.0.2 | grep -qw established
}
routes_exact() {
  local want got
  want=$(lbips external); got=$(router_routes)
  echo "expected: $(tr '\n' ' ' <<<"$want")"; echo "router  : $(tr '\n' ' ' <<<"$got")"
  [[ -n "$want" && "$want" == "$got" ]]
}
cilium_advertised() {
  local out ip
  out=$(cilium bgp routes advertised ipv4 unicast 2>&1)
  for ip in $(lbips external); do grep -qF "$ip" <<<"$out" || { echo "$ip not advertised"; echo "$out"; return 1; }; done
}
router_unchanged() {
  [[ $(sha256sum /etc/ckne-router/frr.conf | awk '{print $1}') == $(cat /var/lib/ckne/q15-frr.sha) ]] &&
  [[ $(podman inspect router --format '{{.Id}}') == $(cat /var/lib/ckne/q15-router.id) ]] &&
  [[ $(podman inspect router --format '{{.State.Running}}') == true ]]
}
templates_filled() { ! grep -l '___' /course/15/*.yaml; }

section "Resources"
check "templates in /course/15 are filled in (no ___ left)" templates_filled
check "exactly one CiliumBGPClusterConfig" 'exactly_one ciliumbgpclusterconfigs.cilium.io'
check "exactly one CiliumBGPPeerConfig" 'exactly_one ciliumbgppeerconfigs.cilium.io'
check "exactly one CiliumBGPAdvertisement" 'exactly_one ciliumbgpadvertisements.cilium.io'
section "1. Peering"
check "cilium bgp peers: local 65001 -> 10.10.0.2 (65000) established" cilium_peer
check "router sees 10.10.0.1 (AS 65001) Established" established
section "2. Announcements"
check "router learned exactly the LB IPs of Services with exposure=external" routes_exact
check "Cilium advertises those LB IPs" cilium_advertised
check "router container and its config unchanged" router_unchanged
summary
