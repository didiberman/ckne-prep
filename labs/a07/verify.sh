# A-07 verification (runs on ckne-taska-07)
pa() { kubectl -n payments get peerauthentication require-mtls -o json; }
code() { kubectl -n "$1" exec "deploy/$2" "${@:3}" -- curl -s -o /dev/null -w '%{http_code}' --max-time 4 http://ledger.payments:8080/ 2>/dev/null; }
checkout_200() { local i c; for i in 1 2 3 4; do c=$(code checkout checkout -c client); [[ $c == 200 ]] && return 0; sleep 2; done; echo "HTTP $c"; return 1; }
legacy_refused() { local i c; for i in 1 2 3 4; do c=$(code legacy batch-report); [[ $c == 000 ]] && return 0; sleep 3; done; echo "HTTP $c"; return 1; }
manifest() { grep -lsE '^kind: *PeerAuthentication' /root/exam/task7/*.yaml /root/exam/task7/*.yml | grep -q .; }

section "PeerAuthentication require-mtls"
check "exists in namespace payments" 'pa >/dev/null'
check "mtls.mode is STRICT" 'pa | jq -e ".spec.mtls.mode == \"STRICT\""'
check "applies to every workload in payments (no selector)" 'pa | jq -e "(.spec.selector.matchLabels // {}) | length == 0"'
check "no mesh-wide PeerAuthentication in istio-system" '[[ -z $(kubectl -n istio-system get peerauthentication -o name) ]]'
check "manifest saved in /root/exam/task7" manifest
section "Clients"
check "checkout (in the mesh) still gets 200" checkout_200
check "batch-report (plain text) gets 000" legacy_refused
section "Constraints"
check "namespace legacy not added to the mesh" 'unchanged legacy-ns ns/legacy'
check "batch-report unchanged and without sidecar" 'unchanged legacy -n legacy deploy/batch-report && ! kubectl -n legacy get pods -o jsonpath="{..initContainers[*].name} {..containers[*].name}" | grep -qw istio-proxy'
summary
