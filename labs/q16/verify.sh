# Q16 verification (runs on ckne5291)
DNS=10.96.53.53
pol() { kubectl -n loire-dns get netpol coredns -o json; }
selects_coredns() {
  local sel n total
  sel=$(pol | jq -r '.spec.podSelector.matchLabels // {} | to_entries | map("\(.key)=\(.value)") | join(",")')
  [[ -n "$sel" ]] || { echo "podSelector is empty (selects every Pod)"; }
  n=$(kubectl -n loire-dns get pods -l "${sel:-}" -o name | wc -l)
  total=$(kubectl -n loire-dns get pods -l app=loire-coredns -o name | wc -l)
  echo "selector '$sel' matches $n pods, CoreDNS pods: $total"
  ((n == total && total > 0))
}
dig_ok() { kubectl -n "$1" exec "deploy/$2" -- dig +short +time=2 +tries=2 $3 @$DNS db.loire.internal | grep -qx 10.20.0.15; }
dig_blocked() { ! kubectl -n "$1" exec "deploy/$2" -- dig +short +time=2 +tries=1 $3 @$DNS db.loire.internal 2>/dev/null | grep -q 10.20.0.15; }
metrics() { kubectl -n "$1" exec "deploy/$2" -- curl -s -m 3 -o /dev/null -w '%{http_code}' "http://$DNS:9153/metrics" 2>/dev/null; }
podip() { kubectl -n loire-dns get pods -l app=loire-coredns -o jsonpath='{.items[0].status.podIP}'; }
health_blocked() { ! kubectl -n loire-app exec deploy/api -- curl -s -m 3 "http://$(podip):8080/health" >/dev/null 2>&1; }
coredns_ready() { [[ $(kubectl -n loire-dns get deploy coredns -o jsonpath='{.status.readyReplicas}') == 2 ]]; }

section "NetworkPolicy coredns"
check "NetworkPolicy coredns exists in loire-dns" 'pol >/dev/null'
check "it selects exactly the CoreDNS Pods" selects_coredns
check "it is an Ingress policy" 'pol | jq -e ".spec.policyTypes // [\"Ingress\"] | index(\"Ingress\")"'
section "1. DNS (UDP + TCP) only from loire-monitoring and loire-app"
check "loire-app/api: UDP works (nslookup db.loire.internal)" 'kubectl -n loire-app exec deploy/api -- nslookup db.loire.internal | grep -q 10.20.0.15'
check "loire-app/api: TCP works" 'dig_ok loire-app api +tcp'
check "loire-app/worker: UDP works" 'dig_ok loire-app worker'
check "loire-monitoring/dashboard: UDP works" 'dig_ok loire-monitoring dashboard'
check "loire-monitoring/dashboard: TCP works" 'dig_ok loire-monitoring dashboard +tcp'
check "loire-guest/visitor: UDP blocked" 'dig_blocked loire-guest visitor'
check "loire-guest/visitor: TCP blocked" 'dig_blocked loire-guest visitor +tcp'
section "2. Metrics 9153 only from dns-scraper"
check "loire-monitoring/dns-scraper -> :9153 works" '[[ $(metrics loire-monitoring dns-scraper) == 200 ]]'
check "loire-monitoring/dashboard -> :9153 blocked" '[[ $(metrics loire-monitoring dashboard) != 200 ]]'
check "loire-app/api -> :9153 blocked" '[[ $(metrics loire-app api) != 200 ]]'
section "3. Everything else denied"
check "loire-app/api -> CoreDNS health port 8080 blocked" health_blocked
check "CoreDNS Pods stay Ready (probes unaffected)" coredns_ready
summary
