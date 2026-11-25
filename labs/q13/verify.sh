# Q13 verification (runs on ckne8532, tests from the 'terminal' VM)
svc() { kubectl -n ganges get svc gaming-stream -o json; }
term() { ssh -o BatchMode=yes -o ConnectTimeout=5 terminal "$@"; }
local_node_works() { term 'curl -s -m 4 192.168.100.31:30013' | grep -q 'Name: gaming-stream'; }
remote_node_drops() { ! term 'curl -s -m 4 192.168.100.32:30013' >/dev/null; }
sticky() {
  local hosts
  hosts=$(term 'for i in $(seq 1 12); do curl -s -m 3 192.168.100.31:30013 | grep ^Hostname; done' | sort -u)
  echo "backends seen: $(wc -l <<<"$hosts") -> $hosts"
  [[ $(grep -c Hostname <<<"$hosts") == 1 ]]
}

section "1. External traffic stays on the node"
check "externalTrafficPolicy is Local" '[[ $(svc | jq -r .spec.externalTrafficPolicy) == Local ]]'
check "terminal -> 192.168.100.31:30013 (node with Pods) works" local_node_works
check "terminal -> 192.168.100.32:30013 (node without Pods) is not forwarded" remote_node_drops
section "2. Client-IP session affinity"
check "sessionAffinity is ClientIP" '[[ $(svc | jq -r .spec.sessionAffinity) == ClientIP ]]'
check "affinity timeout is 3600 seconds" '[[ $(svc | jq -r .spec.sessionAffinityConfig.clientIP.timeoutSeconds) == 3600 ]]'
check "12 requests from the terminal all hit the same Pod" sticky
section "Unchanged"
check "Service is still NodePort 30013" 'svc | jq -e ".spec.type == \"NodePort\" and .spec.ports[0].nodePort == 30013"'
check "Deployment gaming-stream unchanged" 'unchanged q13-deploy deploy gaming-stream -n ganges'
summary
