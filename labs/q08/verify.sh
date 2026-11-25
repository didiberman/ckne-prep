# Q8 verification (runs on ckne2705)
source /etc/ckne/env
AGENT=$(cilium_pod_on "$CP_NAME")
pol() { kubectl get ciliumegressgatewaypolicy snake-egress -o json; }
egress_list() { kubectl -n kube-system exec "$AGENT" -c cilium-agent -- cilium-dbg bpf egress list 2>&1; }
ips() { kubectl -n "$1" get pods -l "app=$2" -o jsonpath='{.items[*].status.podIP}'; }

feature_on() { [[ $(kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.enable-ipv4-egress-gateway}') == true ]]; }
agents_restarted() {
  # agents must have (re)started after the ConfigMap change -> the egress map is populated at all
  egress_list | tee /dev/stderr | grep -q '192.168.100.155'
}
excluded() { pol | jq -e '(.spec.excludedCIDRs | index("10.244.0.0/16")) and (.spec.excludedCIDRs | index("10.96.0.0/12"))'; }
dest_all() { pol | jq -e '.spec.destinationCIDRs | index("0.0.0.0/0")'; }
egress_ip() { pol | jq -e '.spec.egressGateway.egressIP == "192.168.100.155"'; }
gateway_is_master() {
  python3 - "$(pol)" "$(kubectl get node "$CP_NAME" -o json)" <<'PY'
import json, sys
sel = json.loads(sys.argv[1])["spec"]["egressGateway"].get("nodeSelector", {})
labels = json.loads(sys.argv[2])["metadata"]["labels"]
ok = all(labels.get(k) == v for k, v in sel.get("matchLabels", {}).items()) and not sel.get("matchExpressions")
print("nodeSelector:", sel, "matches master:", ok)
sys.exit(0 if ok and sel else 1)
PY
}
map_has_exiters() {
  local out ip
  out=$(egress_list)
  for ip in $(ips snake exiter); do
    grep -E "^$ip\s" <<<"$out" | grep -F "0.0.0.0/0" | grep -F "192.168.100.155" | grep -qF "192.168.100.31" ||
      { echo "missing entry for snake/exiter $ip"; echo "$out"; return 1; }
  done
}
map_no_others() {
  local out ip
  out=$(egress_list)
  for ip in $(ips snake stayer) $(ips lizard exiter); do
    grep -q "^$ip\s" <<<"$out" && { echo "$ip (not snake/app=exiter) is in the egress map"; return 1; }
  done
  return 0
}
map_excludes() {
  local out
  out=$(egress_list)
  grep -qF '10.244.0.0/16' <<<"$out" && grep -qF '10.96.0.0/12' <<<"$out" || { echo "$out"; return 1; }
}

section "1. Egress gateway feature"
check "cilium-config: enable-ipv4-egress-gateway=true" feature_on
check "Cilium agents running with the feature (egress map populated)" agents_restarted
check "Cilium agents and operator Ready" 'kubectl -n kube-system rollout status ds/cilium --timeout=30s && kubectl -n kube-system rollout status deploy/cilium-operator --timeout=30s'
section "2. CiliumEgressGatewayPolicy snake-egress"
check "policy snake-egress exists" 'pol >/dev/null'
check "destinationCIDRs contains 0.0.0.0/0" dest_all
check "excludedCIDRs contain 10.244.0.0/16 and 10.96.0.0/12" excluded
check "egressIP is 192.168.100.155" egress_ip
check "gateway nodeSelector selects the master node only" gateway_is_master
section "BPF state (cilium-dbg bpf egress list)"
check "every snake/app=exiter Pod -> 0.0.0.0/0 via 192.168.100.31, egress IP .155" map_has_exiters
check "no other Pods (snake/stayer, lizard/exiter) are selected" map_no_others
check "Pod and Service CIDRs are excluded in the map" map_excludes
summary
