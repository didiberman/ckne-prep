# Q4 verification (runs on ckne2705)
svc() { kubectl -n thames get svc req-multiple -o json; }
target_ok() {
  local tp
  tp=$(svc | jq -r '.spec.ports[0].targetPort')
  echo "targetPort=$tp"
  [[ "$tp" == 8080 ]] || [[ "$tp" != [0-9]* && -n $(kubectl -n thames get deploy req-multiple -o json | jq -r --arg n "$tp" '.spec.template.spec.containers[].ports[]? | select(.name==$n and .containerPort==8080) | .name') ]]
}
no_nodeport() { svc | jq -e '[.spec.ports[] | select(.nodePort != null)] | length == 0'; }
lb_ip() { svc | jq -r '.status.loadBalancer.ingress[0].ip // empty'; }
lb_from_metallb() {
  local ip
  ip=$(lb_ip); echo "LB IP: ${ip:-<none>}"
  [[ "$ip" =~ ^192\.168\.100\.([0-9]+)$ ]] && ((BASH_REMATCH[1] >= 200 && BASH_REMATCH[1] <= 220))
}
reachable() {
  local ip port
  ip=$(lb_ip); port=$(svc | jq -r '.spec.ports[0].port')
  curl -s -m 5 "http://$ip:$port" | grep -q "Name: req-multiple"
}
all_endpoints() {
  local n
  n=$(kubectl -n thames get endpointslices -l kubernetes.io/service-name=req-multiple -o json | jq '[.items[].endpoints[]? | select(.conditions.ready)] | length')
  echo "ready endpoints: $n"; [[ $n == 3 ]]
}

section "1. targetPort"
check "targetPort points at the container port 8080" target_ok
section "2. Scale"
check "Deployment req-multiple has 3 ready replicas" '[[ $(kubectl -n thames get deploy req-multiple -o jsonpath={.status.readyReplicas}) == 3 ]]'
check "Service has 3 ready endpoints" all_endpoints
section "3. LoadBalancer without NodePort"
check "Service type is LoadBalancer" '[[ $(svc | jq -r .spec.type) == LoadBalancer ]]'
check "allocateLoadBalancerNodePorts is false" '[[ $(svc | jq -r .spec.allocateLoadBalancerNodePorts) == false ]]'
check "no NodePort assigned on any port" no_nodeport
section "4. Reachable via LoadBalancer IP"
check "MetalLB assigned an IP from its pool" lb_from_metallb
check "Service answers on <LB-IP>:<port>" reachable
summary
