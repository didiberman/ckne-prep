# A-09 verification (runs on ckne-taska-09)
RESULTS=$(kubectl -n retail exec deploy/shopper -c client -- sh -c \
  'for i in $(seq 1 40); do c=$(curl -s -o /tmp/b -w "%{http_code}" --max-time 5 http://web-ui:8080/); echo "$c $(cat /tmp/b)"; done' 2>/dev/null)
n() { grep -c "$1" <<<"$RESULTS"; }
vs() { kubectl -n retail get virtualservice pricing -o json; }
weights() { vs | jq -c '[.spec.http[].route[] | {subset: .destination.subset, weight}] | sort_by(.subset)'; }

section "40 requests shopper -> web-ui -> cart -> pricing"
check "every request returns 200" '[[ $(grep -c "^200 " <<<"$RESULTS") == 40 ]] || { grep -v "^200 " <<<"$RESULTS" | head -3; false; }'
check "pricing-v2 answers part of the traffic (2-16 of 40)" 'v=$(n "pricing-v2 ok$"); echo "v2: $v"; ((v >= 2 && v <= 16))'
check "pricing-v1 answers the rest" '[[ $(( $(n "pricing-v1 ok$") + $(n "pricing-v2 ok$") )) == 40 ]]'
section "Constraints"
check "VirtualService pricing still splits v1 80 / v2 20" '[[ $(weights) == "[{\"subset\":\"v1\",\"weight\":80},{\"subset\":\"v2\",\"weight\":20}]" ]] || weights'
check "Deployments and pod labels unchanged" 'unchanged retail -n retail deploy/web-ui deploy/cart deploy/pricing-v1 deploy/pricing-v2 deploy/shopper'
check "all retail Pods still in the mesh (istio-proxy)" '[[ $(kubectl -n retail get ns retail -o jsonpath="{.metadata.labels.istio-injection}") == enabled ]] && kubectl -n retail get pods -o json | jq -e "all(.items[]; any((.spec.initContainers // []) + .spec.containers | .[]; .name == \"istio-proxy\"))"'
summary
