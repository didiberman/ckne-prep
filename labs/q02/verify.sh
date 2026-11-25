# Q2 verification (runs on ckne8532)
CURL_TIMEOUT=3
dns_ok() { kubectl -n congo-payments exec deploy/payments -- nslookup -timeout=3 kubernetes.default.svc.cluster.local; }
blocked() { ! kreach "$@"; }
no_cnp_elsewhere() {
  local n
  n=$(kubectl get cnp -A -o json | jq '[.items[] | select(.metadata.namespace != "congo-payments")] | length')
  [[ $n == 0 ]] || { echo "CiliumNetworkPolicies outside congo-payments: $n"; return 1; }
  n=$(kubectl get ccnp -o json 2>/dev/null | jq '.items | length')
  [[ ${n:-0} == 0 ]] || { echo "CiliumClusterwideNetworkPolicies exist: $n"; return 1; }
}
new_policy_exists() {
  local n
  n=$(( $(kubectl -n congo-payments get netpol --no-headers 2>/dev/null | grep -vc '^default-deny-all ') + $(kubectl -n congo-payments get cnp --no-headers 2>/dev/null | wc -l) ))
  ((n >= 1)) || { echo "no additional policy in congo-payments"; return 1; }
}

section "Constraints"
check "existing policy default-deny-all is unchanged" 'unchanged q02-deny networkpolicy default-deny-all -n congo-payments'
check "at least one additional policy exists in congo-payments" new_policy_exists
check "no NetworkPolicies added in congo-checkout" 'unchanged q02-other-ns-netpol networkpolicy -n congo-checkout'
check "no NetworkPolicies added in congo-analytics" 'unchanged q02-other-ns-netpol2 networkpolicy -n congo-analytics'
check "no Cilium policies outside congo-payments / cluster-wide" no_cnp_elsewhere
check "workloads in congo-payments unchanged" 'unchanged q02-workloads deploy,sts,svc -n congo-payments'

section "Required connections"
check "1. payments resolves DNS via CoreDNS" dns_ok
check "2. payments -> database:5432" 'kreach congo-payments deploy/payments database.congo-payments:5432'
check "3. checkout -> payments:8080" 'kreach congo-checkout deploy/checkout payments.congo-payments:8080'
check "4. analytics -> payments:9090" 'kreach congo-analytics deploy/analytics payments.congo-payments:9090'

section "Still locked down (least privilege)"
check "checkout -> payments:9090 is blocked" 'blocked congo-checkout deploy/checkout payments.congo-payments:9090'
check "analytics -> payments:8080 is blocked" 'blocked congo-analytics deploy/analytics payments.congo-payments:8080'
check "cart (other pod in congo-checkout) -> payments:8080 is blocked" 'blocked congo-checkout deploy/cart payments.congo-payments:8080'
check "checkout -> database:5432 is blocked" 'blocked congo-checkout deploy/checkout database.congo-payments:5432'
check "payments -> internet (1.1.1.1:80) is blocked" 'blocked congo-payments deploy/payments http://1.1.1.1'
summary
