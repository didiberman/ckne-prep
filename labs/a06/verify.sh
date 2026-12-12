# A-06 verification (runs on ckne-taska-06)
pols() { kubectl get networkpolicy -n default -o json | jq '[.items[] | select(.spec.podSelector.matchLabels.app == "server")]'; }
code() { kubectl exec "$1" -- curl -s -o /dev/null -w '%{http_code}' --max-time 4 http://server 2>/dev/null; }
gets_200() { local i c; for i in 1 2 3 4; do c=$(code deploy/client); [[ $c == 200 ]] && return 0; sleep 2; done; echo "HTTP $c"; return 1; }
times_out() { local c; c=$(code "$1"); [[ $c == 000 ]] || { echo "HTTP $c"; return 1; }; }
manifest() { grep -lsE '^kind: *NetworkPolicy' /root/exam/task6/*.yaml /root/exam/task6/*.yml | grep -q .; }

section "NetworkPolicy"
check "a NetworkPolicy in default selects app=server" 'pols | jq -e "length > 0"'
check "it allows ingress from Pods labelled app=client" 'pols | jq -e "any(.[]; any(.spec.ingress[]?; any(.from[]?; .podSelector.matchLabels.app == \"client\" and (.namespaceSelector == null))))"'
check "selects by label, not by IP (no ipBlock)" 'pols | jq -e "all(.[]; [.. | objects | has(\"ipBlock\")] | any | not)"'
check "manifest saved in /root/exam/task6" manifest
section "Connectivity"
check "client (app=client) gets HTTP 200" gets_200
check "other-client (app=other) times out" 'times_out deploy/other-client'
check "unlabeled Pod times out" 'times_out unlabeled'
section "Constraints"
check "no Deployment, Pod or label changed" 'unchanged workloads -n default deploy/server deploy/client deploy/other-client pod/unlabeled'
check "Pod unlabeled still has no labels" 'kubectl get pod unlabeled -o json | jq -e "(.metadata.labels // {}) | length == 0"'
summary
