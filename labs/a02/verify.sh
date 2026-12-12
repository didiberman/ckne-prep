# A-02 verification (runs on ckne-taska-02)
svc() { kubectl get svc web -o json; }
code() { kubectl exec deploy/test-client -- curl -s -o /dev/null -w '%{http_code}' --max-time 5 http://web 2>/dev/null; }
gets_200() { local i c; for i in 1 2 3 4 5; do c=$(code); [[ $c == 200 ]] && return 0; sleep 2; done; echo "HTTP $c"; return 1; }

section "Service web"
check "Service web exists and listens on port 80" 'svc | jq -e "any(.spec.ports[]; .port == 80)"'
check "still selects the web Pods (app=web)" 'svc | jq -e ".spec.selector == {\"app\": \"web\"}"'
check "port 80 sends to the container port (8080 or \"http\")" 'svc | jq -e "any(.spec.ports[]; .port == 80 and (.targetPort == 8080 or .targetPort == \"http\"))"'
check "EndpointSlice lists the web Pods on port 8080" 'kubectl get endpointslice -l kubernetes.io/service-name=web -o json | jq -e "[.items[].ports[]?.port] | index(8080)"'
section "Connectivity"
check "test-client gets HTTP 200 from http://web" gets_200
section "Constraints"
check "web Deployment unchanged" 'unchanged web -n default deploy/web'
check "web Pods Ready" 'kubectl rollout status deploy/web --timeout=20s'
summary
