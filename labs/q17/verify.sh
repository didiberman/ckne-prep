# Q17 verification (runs on ckne2705)
dep() { kubectl -n danube get deploy proxy-app -o json; }
init() { dep | jq '[.spec.template.spec.initContainers[]? | select(.image | test("^(docker\\.io/)?(library/)?alpine(:.*)?$"))][0]'; }
cmdline() { init | jq -r '((.command // []) + (.args // [])) | join(" ")'; }
caps_ok() {
  init | jq -e '(.securityContext.capabilities.add // []) as $a | ($a | index("NET_ADMIN")) != null and ($a - ["NET_ADMIN", "NET_RAW"] | length) == 0 and (.securityContext.privileged // false) == false'
}
via_service() {
  local ip ok=0 i
  ip=$(kubectl -n danube get svc proxy-svc -o jsonpath='{.spec.clusterIP}')
  for i in 1 2 3 4 5 6; do curl -s -m 3 "http://$ip:1234" | grep -q 'Welcome to nginx' && ok=$((ok + 1)); done
  echo "$ok/6 requests to $ip:1234 answered by nginx"; ((ok == 6))
}
from_pod() { kubectl run -n danube ckne-verify-$$ --rm -i --restart=Never --image=nicolaka/netshoot:v0.17 --quiet -- curl -s -m 5 proxy-svc.danube:1234 | grep -q 'Welcome to nginx'; }

section "1+2. initContainer"
check "Deployment has an alpine initContainer" '[[ $(init) != null ]]'
check "it installs nftables via apk" 'cmdline | grep -q "apk add" && cmdline | grep -q nftables'
check "it has NET_ADMIN (only the needed capability), not privileged" caps_ok
check "rollout complete, all Pods Ready" 'kubectl -n danube rollout status deploy/proxy-app --timeout=60s && [[ $(dep | jq .status.readyReplicas) == $(dep | jq .spec.replicas) ]]'
section "3. Service works on port 1234"
check "Service proxy-svc unchanged (port 1234 -> 8080)" 'unchanged q17-svc svc proxy-svc -n danube'
check "Service ClusterIP:1234 reaches nginx on every request" via_service
check "proxy-svc.danube:1234 works from a Pod" from_pod
summary
