# Q9 verification (runs on ckne1074)
CURL_TIMEOUT=4
code() { local who=$1; shift; kcode tagus "deploy/$who" "$@"; }
expect() { local c; c=$(code "${@:2}"); echo "got $c"; [[ "$c" == "$1" ]]; }
blocked() { local c; c=$(code "$@"); echo "got ${c:-none}"; [[ "$c" == 000 || -z "$c" ]]; }
reporter_selected() {
  kubectl -n tagus get cnp -o json | jq -e '[.items[] | select(.spec.endpointSelector.matchLabels.app == "reporter" or (.spec.endpointSelector.matchLabels["k8s:app"] == "reporter"))] | length > 0'
}
external_dns_blocked() { ! kubectl -n tagus exec deploy/reporter -- dig +time=2 +tries=1 @1.1.1.1 example.com >/dev/null 2>&1; }
cluster_dns_ok() { kubectl -n tagus exec deploy/reporter -- nslookup -timeout=3 inventory.tagus.svc.cluster.local >/dev/null; }

section "CiliumNetworkPolicy"
check "a CiliumNetworkPolicy in tagus selects app=reporter" reporter_selected
section "1. reporter -> inventory: only GET /stock/..."
check "reporter GET /stock/42 -> 200" 'expect 200 reporter inventory:8080/stock/42'
check "reporter GET /stock/ -> 200" 'expect 200 reporter inventory:8080/stock/'
check "reporter DELETE /stock/42 -> 403" 'expect 403 reporter -X DELETE inventory:8080/stock/42'
check "reporter POST /stock/42 -> 403" 'expect 403 reporter -X POST inventory:8080/stock/42'
check "reporter GET /admin -> 403" 'expect 403 reporter inventory:8080/admin'
check "reporter GET /stockpile -> 403 (path must start with /stock/)" 'expect 403 reporter inventory:8080/stockpile'
section "2+3. DNS only via CoreDNS, nothing else"
check "reporter resolves names via CoreDNS" cluster_dns_ok
check "reporter cannot use an external DNS server" external_dns_blocked
check "reporter -> auditor:80 is dropped" 'blocked reporter auditor'
check "reporter -> internet (1.1.1.1) is dropped" 'blocked reporter http://1.1.1.1'
section "4. Other Pods not affected"
check "auditor DELETE /stock/42 -> 200" 'expect 200 auditor -X DELETE inventory:8080/stock/42'
check "auditor GET /admin -> 200" 'expect 200 auditor inventory:8080/admin'
check "auditor -> internet still works" 'kreach tagus deploy/auditor http://1.1.1.1'
summary
