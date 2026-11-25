# Q14 verification (runs on ckne4619)
audit_mode() { [[ $(kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.policy-audit-mode}') == true ]]; }
helm_audit() { helm get values cilium -n kube-system -o json | jq -e '.policyAuditMode == true'; }
helm_kept() { helm get values cilium -n kube-system -o json | jq -e '.kubeProxyReplacement == true and .hubble.ui.enabled == true and .hubble.relay.enabled == true and .ipam.mode == "cluster-pool"'; }
deny_policies() { kubectl get cnp -A -o json | jq -e '[.items[] | select(.spec.egressDeny or .spec.ingressDeny or (.specs // [] | any(.egressDeny or .ingressDeny)))] | length >= 1'; }

# Generate the 5 test connections + 1 extra each way, then read AUDIT flows from the agent's Hubble
FLOWS=/tmp/q14-flows.json
generate() {
  local since
  since=$(date -u +%Y-%m-%dT%H:%M:%SZ)
  sleep 1
  kubectl -n yukon-client exec deploy/client-v1 -- curl -s -m 3 -o /dev/null messenger.yukon-messenger:2222
  kubectl -n yukon-client exec deploy/client-v1 -- curl -s -m 3 -o /dev/null messenger.yukon-messenger:9999
  kubectl -n yukon-client exec deploy/client-v2 -- curl -s -m 3 -o /dev/null messenger.yukon-messenger:9999
  kubectl -n yukon-messenger exec sts/messenger -- curl -s -m 3 -o /dev/null http://1.1.1.1
  kubectl -n yukon-client exec deploy/client-v2 -- curl -s -m 3 -o /dev/null messenger.yukon-messenger:2222
  kubectl -n yukon-messenger exec sts/messenger -- curl -s -m 3 -o /dev/null client-v2.yukon-client
  kubectl -n yukon-client exec deploy/client-v1 -- curl -s -m 3 -o /dev/null client-v2.yukon-client
  sleep 4
  kubectl -n kube-system exec ds/cilium -c cilium-agent -- hubble observe --since "$since" --verdict AUDIT -o json > "$FLOWS" 2>/dev/null
}
generate >/dev/null 2>&1
q() { jq -c "select($1)" "$FLOWS" | head -1; }
SRC='.flow.source.namespace == "%s" and (.flow.source.pod_name | startswith("%s"))'
flow_exists() { [[ -n $(q "$1") ]] || { echo "no AUDIT flow matching: $1"; return 1; }; }
flow_absent() { local f; f=$(q "$1"); [[ -z "$f" ]] || { echo "unexpected AUDIT flow: ${f:0:300}"; return 1; }; }
c1='((.flow.source.pod_name // "") | startswith("client-v1"))'
c2='((.flow.source.pod_name // "") | startswith("client-v2"))'
ms='((.flow.source.pod_name // "") | startswith("messenger"))'
to_msg='(.flow.destination.pod_name // "" | startswith("messenger"))'
port() { echo "(.flow.l4.TCP.destination_port == $1)"; }
only_expected() {
  local bad
  bad=$(jq -c "select(.flow.verdict == \"AUDIT\") | select(
      (($c1) and $to_msg) or
      (($c2) and $to_msg and $(port 9999)) or
      (($ms) and (.flow.destination.namespace // \"\") == \"\" and (.flow.IP.destination == \"1.1.1.1\"))
    | not) | [.flow.source.pod_name, .flow.destination.pod_name // .flow.IP.destination, .flow.l4] " "$FLOWS" | sort -u | head -5)
  [[ -z "$bad" ]] || { echo "other traffic is AUDITed (your policies affect it):"; echo "$bad"; return 1; }
}

AUDIT_LOG=/course/14/audit.log
log_check() {
  python3 - <<'PY'
import json, re, sys
lines = [l for l in open("/course/14/audit.log").read().splitlines() if l.strip()]
want = {"client-v1 -> messenger:2222": False, "client-v2 -> messenger:9999": False, "messenger -> 1.1.1.1:80": False}
bad = []
for l in lines:
    try:
        f = json.loads(l).get("flow", json.loads(l))
        src = f.get("source", {}).get("pod_name", ""); dst = f.get("destination", {}).get("pod_name", "") or f.get("IP", {}).get("destination", "")
        dport = str(((f.get("l4") or {}).get("TCP") or {}).get("destination_port", "")); audit = f.get("verdict") == "AUDIT"
        text = "%s -> %s:%s" % (src, dst, dport)
    except ValueError:
        audit = "AUDIT" in l
        text = l
    def m(s, d, p): return re.search(r"%s[\w-]*(:\d+)?\s.*->\s+\S*%s[\w./-]*:%s\b" % (s, d, p), text) is not None
    if audit and m("client-v1", "messenger", "2222"): want["client-v1 -> messenger:2222"] = True
    elif audit and m("client-v2", "messenger", "9999"): want["client-v2 -> messenger:9999"] = True
    elif audit and m("messenger", r"1\.1\.1\.1", "80"): want["messenger -> 1.1.1.1:80"] = True
    else: bad.append(l[:160])
for k, v in want.items(): print(("found   " if v else "MISSING ") + k)
for b in bad: print("unexpected line:", b)
sys.exit(0 if all(want.values()) and not bad else 1)
PY
}

section "1. Policy audit mode"
check "cilium-config: policy-audit-mode=true" audit_mode
check "set through the Helm release (cilium upgrade)" helm_audit
check "existing Helm values kept" helm_kept
section "2. Deny policies (checked with live traffic + Hubble)"
check "CiliumNetworkPolicies with deny rules exist" deny_policies
check "client-v1 -> messenger:2222 is AUDIT" "flow_exists '$c1 and $to_msg and $(port 2222)'"
check "client-v1 -> messenger:9999 is AUDIT (any port)" "flow_exists '$c1 and $to_msg and $(port 9999)'"
check "client-v2 -> messenger:9999 is AUDIT" "flow_exists '$c2 and $to_msg and $(port 9999)'"
check "messenger -> internet (1.1.1.1) is AUDIT" "flow_exists '$ms and .flow.IP.destination == \"1.1.1.1\"'"
check "client-v2 -> messenger:2222 is NOT AUDIT" "flow_absent '$c2 and $to_msg and $(port 2222)'"
check "messenger -> client-v2 (in-cluster) is NOT AUDIT" "flow_absent '$ms and (.flow.destination.pod_name // \"\" | startswith(\"client-v2\"))'"
check "no other traffic (DNS, ...) is AUDITed" only_expected
check "traffic still flows in audit mode (client-v1 -> messenger:2222)" 'kreach yukon-client deploy/client-v1 messenger.yukon-messenger:2222'
section "3. /course/14/audit.log"
check "file exists" '[[ -s /course/14/audit.log ]]'
check "exactly one AUDIT flow per denied connection, nothing else" log_check
summary
