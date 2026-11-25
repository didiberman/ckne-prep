# Q3 verification (runs on ckne9348)
CURL_TIMEOUT=5
code() { kubectl -n seine exec "deploy/$1" -- curl -s -o /dev/null -w '%{http_code}' -m 5 -X "$2" "ledger:8080$3"; }
expect() { local c; c=$(code "$1" "$2" "$3"); echo "got HTTP $c"; [[ "$c" == "$4" ]]; }
denied_by_waypoint() {
  local body
  body=$(kubectl -n seine exec deploy/billing -- curl -s -m 5 -X DELETE ledger:8080/admin)
  echo "body: $body"
  grep -q "RBAC: access denied" <<<"$body"
}
ap_targets_waypoint() {
  # L7 rules are only enforced by the waypoint -> policy must use targetRefs (Service or Gateway)
  kubectl -n seine get authorizationpolicy ledger -o json | jq -e '(.spec.targetRefs // [.spec.targetRef] | map(select(. != null)) | length) > 0'
}
svc_uses_waypoint() {
  local s n
  s=$(kubectl -n seine get svc ledger -o jsonpath='{.metadata.labels.istio\.io/use-waypoint}')
  n=$(kubectl get ns seine -o jsonpath='{.metadata.labels.istio\.io/use-waypoint}')
  echo "service label=$s namespace label=$n"
  [[ "$s" == waypoint || ( -z "$s" && "$n" == waypoint ) ]]
}

section "1+2. Ambient mesh and waypoint"
check "namespace seine has istio.io/dataplane-mode=ambient" '[[ $(kubectl get ns seine -o jsonpath="{.metadata.labels.istio\.io/dataplane-mode}") == ambient ]]'
check "Service ledger uses waypoint 'waypoint'" svc_uses_waypoint
check "waypoint Gateway is Programmed" '[[ $(kubectl -n seine get gateway waypoint -o jsonpath="{.status.conditions[?(@.type==\"Programmed\")].status}") == True ]]'

section "3. AuthorizationPolicy ledger"
check "AuthorizationPolicy 'ledger' exists in seine" 'kubectl -n seine get authorizationpolicy ledger'
check "policy is attached via targetRefs (enforced at the waypoint)" ap_targets_waypoint
check "billing POST /payments/7 -> 200" 'expect billing POST /payments/7 200'
check "billing DELETE /payments/9 -> 200 (any method)" 'expect billing DELETE /payments/9 200'
check "billing DELETE /admin -> 403" 'expect billing DELETE /admin 403'
check "billing GET /reports -> 403 (billing only on /payments/)" 'expect billing GET /reports 403'
check "analytics GET /reports -> 200" 'expect analytics GET /reports 200'
check "analytics GET /payments/1 -> 200 (GET on any path)" 'expect analytics GET /payments/1 200'
check "analytics POST /reports -> 403" 'expect analytics POST /reports 403'
check "denials come from the waypoint (RBAC: access denied)" denied_by_waypoint
summary
