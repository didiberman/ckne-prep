# A-03 verification (runs on ckne-taska-03)
route() { kubectl -n shop get httproute shop-canary -o json; }
GW=$(kubectl -n shop get gateway shop-gateway -o jsonpath='{.status.addresses[0].value}')
get() { curl -s -m 5 -H 'Host: shop.example.com' "$@" "http://$GW/" | tr -d '[:space:]'; }
always() { # expected curl-args... : 5 requests, all must answer the same version
  local want=$1 i got
  shift
  for i in 1 2 3 4 5; do got=$(get "$@"); [[ $got == "$want" ]] || { echo "request $i answered '$got'"; return 1; }; done
}
manifest() { grep -lsE '^kind: *HTTPRoute' /root/exam/task3/*.yaml /root/exam/task3/*.yml | grep -q .; }

section "HTTPRoute shop-canary"
check "exists in namespace shop" 'route >/dev/null'
check "attached to Gateway shop-gateway" 'route | jq -e "any(.spec.parentRefs[]; .name == \"shop-gateway\" and ((.namespace // \"shop\") == \"shop\"))"'
check "for host shop.example.com" 'route | jq -e ".spec.hostnames | index(\"shop.example.com\")"'
check "Accepted and ResolvedRefs" 'route | jq -e "[.status.parents[]? | .conditions[] | select(.type == \"Accepted\" or .type == \"ResolvedRefs\") | .status] | length == 2 and all(. == \"True\")"'
check "manifest saved in /root/exam/task3" manifest
section "Traffic through the Gateway ($GW)"
check "no header -> v1" 'always v1'
check "x-canary: true -> v2" 'always v2 -H "x-canary: true"'
check "x-canary: false -> v1 (exact match, not just header present)" 'always v1 -H "x-canary: false"'
summary
