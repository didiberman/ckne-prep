# Q6 verification (runs on ckne5291)
PROM=http://127.0.0.1:30006
ds_ns() { kubectl get ds -A -o json | jq -r '.items[] | select(.metadata.name == "node-exporter") | .metadata.namespace' | head -1; }
NS=$(ds_ns); NS=${NS:-prometheus}
ds() { kubectl -n "$NS" get ds node-exporter -o json; }
nodes() { kubectl get nodes --no-headers | wc -l; }
on_every_node() {
  local d r n
  d=$(ds | jq .status.desiredNumberScheduled); r=$(ds | jq .status.numberReady); n=$(nodes)
  echo "desired=$d ready=$r nodes=$n"; [[ $d == "$n" && $r == "$n" ]]
}
hostport_reachable() {
  local ip
  for ip in $(kubectl get nodes -o jsonpath='{.items[*].status.addresses[?(@.type=="InternalIP")].address}'); do
    curl -s -m 5 "http://$ip:9100/metrics" | grep -q '^node_network_info' || { echo "nothing on $ip:9100"; return 1; }
  done
}
pod_dns() {
  local p
  p=$(kubectl -n "$NS" get pods -l "$(ds | jq -r '.spec.selector.matchLabels | to_entries | map("\(.key)=\(.value)") | join(",")')" -o name | head -1)
  kubectl -n "$NS" exec "$p" -- cat /etc/resolv.conf | tee /dev/stderr | grep -q 'nameserver 10.96.0.10'
}
targets_up() {
  curl -s "$PROM/api/v1/query" --data-urlencode 'query=up{job="node"}' | jq -e '.data.result | length > 0 and all(.value[1] == "1")'
}
result_ok() {
  python3 - <<'PY'
import re, sys
t = open("/course/6/result.txt").read()
devs = set(re.findall(r'device[="\s:]+"?([A-Za-z0-9_.-]+)', t))
print("devices found in result.txt:", devs or "none")
ok = "cilium_host" in t and devs == {"cilium_host"}
sys.exit(0 if ok else 1)
PY
}
result_has_series() {
  # must contain the series of the node (its cilium_host MAC address is part of node_network_info)
  local mac
  mac=$(cat /sys/class/net/cilium_host/address)
  grep -qi "$mac" /course/6/result.txt || { echo "cilium_host address $mac not found"; return 1; }
}

section "1. DaemonSet node-exporter"
check "DaemonSet node-exporter exists (namespace: $NS)" 'ds >/dev/null'
check "image is prom/node-exporter:v1" '[[ $(ds | jq -r ".spec.template.spec.containers[0].image") == prom/node-exporter:v1 ]]'
check "Pods use the host network" '[[ $(ds | jq -r .spec.template.spec.hostNetwork) == true ]]'
check "runs and is Ready on every node" on_every_node
check "metrics reachable on <node-ip>:9100" hostport_reachable
check "no additional Service was created" 'unchanged q06-services service -A'
check "Prometheus scrapes all node targets (up == 1)" targets_up
section "2. Cluster DNS inside the Pods"
check "dnsPolicy is ClusterFirstWithHostNet" '[[ $(ds | jq -r .spec.template.spec.dnsPolicy) == ClusterFirstWithHostNet ]]'
check "Pod resolv.conf points at cluster DNS 10.96.0.10" pod_dns
section "3. /course/6/result.txt"
check "file exists" '[[ -s /course/6/result.txt ]]'
check "contains node_network_info for device cilium_host only" result_ok
check "contains the real query output (cilium_host MAC)" result_has_series
summary
