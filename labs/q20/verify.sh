# Q20 verification (runs on ckne5291)
svc() { kubectl -n tigris-east-a get svc inspector -o json; }
pod_ips() { kubectl -n tigris-east-b get pods -l app=inspector,zone=east-b -o json | jq -r '.items[] | select(.status.phase == "Running") | .status.podIP' | sort; }
slices() { kubectl -n tigris-east-a get endpointslices -l kubernetes.io/service-name=inspector -o json; }
slice_ips() { slices | jq -r '.items[].endpoints[]?.addresses[]' | sort -u; }
ips_match() {
  local want got
  want=$(pod_ips); got=$(slice_ips)
  echo "inspector Pods: $(tr '\n' ' ' <<<"$want")"; echo "EndpointSlice : $(tr '\n' ' ' <<<"$got")"
  [[ -n "$want" && "$want" == "$got" ]]
}
slice_port() {
  local name
  name=$(svc | jq -r '.spec.ports[0].name // ""')
  slices | jq -e --arg n "$name" 'all(.items[]; .addressType == "IPv4" and any(.ports[]; .port == 8080 and ((.name // "") == $n) and ((.protocol // "TCP") == "TCP")))'
}
monitor_ok() {
  local i ok=0
  for i in 1 2 3 4 5 6; do
    kubectl -n tigris-east-lb exec deploy/monitor -- curl -s -m 3 inspector.tigris-east-a:80 | grep -q 'Name: inspector-east-b' && ok=$((ok + 1))
  done
  echo "$ok/6 requests succeeded"; ((ok == 6))
}

section "1. Service inspector in tigris-east-a"
check "Service exists" 'svc >/dev/null'
check "it has no selector" 'svc | jq -e ".spec.selector == null or .spec.selector == {}"'
check "it listens on port 80" 'svc | jq -e "any(.spec.ports[]; .port == 80)"'
section "2. EndpointSlice"
check "an EndpointSlice is linked via kubernetes.io/service-name=inspector" 'slices | jq -e ".items | length >= 1"'
check "it contains exactly the IPs of all inspector Pods" ips_match
check "it uses the Pods' port 8080 (name matching the Service port)" slice_port
check "monitor reaches inspector.tigris-east-a:80" monitor_ok
section "No existing resources altered"
check "tigris-east-b unchanged" 'unchanged q20-b deploy,svc -n tigris-east-b'
check "tigris-east-lb unchanged" 'unchanged q20-lb deploy,svc,netpol -n tigris-east-lb'
check "tigris-east-a quota unchanged" 'unchanged q20-a-quota resourcequota -n tigris-east-a'
summary
