# A-05 verification (runs on ckne-taska-05)
source /etc/ckne/env
pol() { kubectl get ciliumegressgatewaypolicy billing-egress -o json; }
AGENT=$(cilium_pod_on "$CP_NAME")
egress_list() { kubectl -n kube-system exec "$AGENT" -c cilium-agent -- cilium-dbg bpf egress list 2>&1; }
map_ok() {
  local ip out
  ip=$(kubectl -n billing get pod -l app=invoice-sender -o jsonpath='{.items[0].status.podIP}')
  out=$(egress_list)
  grep -E "^$ip\s" <<<"$out" | grep -F 172.18.250.10/32 | grep -qF 172.18.250.42 || { echo "$out"; return 1; }
}
granted() { local i o; for i in 1 2 3 4; do o=$(kubectl -n billing exec deploy/invoice-sender -- curl -s --max-time 5 http://172.18.250.10:8000 2>/dev/null); [[ $o == "Access granted" ]] && return 0; sleep 3; done; echo "got '$o'"; return 1; }

section "Policy billing-egress"
check "exists" 'pol >/dev/null'
check "destination still only the API (172.18.250.10/32)" 'pol | jq -e ".spec.destinationCIDRs == [\"172.18.250.10/32\"]"'
check "still selects invoice-sender in billing" 'pol | jq -e "any(.spec.selectors[]; .podSelector.matchLabels.app == \"invoice-sender\")"'
check "gateway is the role=egress node" 'pol | jq -e ".spec.egressGateway.nodeSelector.matchLabels.role == \"egress\""'
check "BPF egress map: invoice-sender -> 172.18.250.10/32 with egress IP 172.18.250.42" map_ok
section "API"
check "invoice-sender gets 'Access granted'" granted
section "Constraints"
check "invoice-sender Deployment unchanged" 'unchanged sender -n billing deploy/invoice-sender'
check "node labels unchanged" 'unchanged nodes nodes'
check "net0 addresses unchanged" 'diff /var/lib/ckne/baseline/net0.addrs <(ip -4 -o addr show net0 | awk "{print \$4}" | sort)'
summary
