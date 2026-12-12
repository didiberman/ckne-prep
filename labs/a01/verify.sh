# A-01 verification (runs on ckne1-control-plane)
cfg() { kubectl -n kube-system get cm cilium-config -o jsonpath="{.data.$1}"; }
in_pool() { python3 -c 'import ipaddress,sys; n=ipaddress.ip_network("10.200.0.0/16"); a=sys.argv[1:]; print(a); sys.exit(0 if a and all(ipaddress.ip_network(x, strict=False).subnet_of(n) for x in a) else 1)' "$@"; }
pod_ip() { kubectl get pod -l "app=$1" -o jsonpath='{.items[0].status.podIP}'; }
pod_node() { kubectl get pod -l "app=$1" -o jsonpath='{.items[0].spec.nodeName}'; }
node_cidrs_ok() {
  local n c
  for n in ckne1-control-plane ckne1-worker; do
    c=$(kubectl get ciliumnode "$n" -o jsonpath='{.spec.ipam.podCIDRs[*]}')
    [[ $(wc -w <<<"$c") == 1 && $c == */24 ]] || { echo "$n: '$c'"; return 1; }
    in_pool "$c" >/dev/null || { echo "$n: $c not in 10.200.0.0/16"; return 1; }
  done
}
says_ok() { local i o; for i in 1 2 3; do o=$(kubectl exec deploy/probe -- curl -s --max-time 5 http://echo:8080 2>/dev/null); [[ $o == ok ]] && return 0; sleep 3; done; echo "got '$o'"; return 1; }

section "Cilium"
check "Cilium 1.20.4 agents running" 'kubectl -n kube-system get ds cilium -o jsonpath="{.spec.template.spec.containers[0].image}" | grep -q ":v1.20.4" && kubectl -n kube-system rollout status ds/cilium --timeout=30s'
check "IPAM mode cluster-pool" '[[ $(cfg ipam) == cluster-pool ]]'
check "pool 10.200.0.0/16, /24 per node" '[[ $(cfg cluster-pool-ipv4-cidr) == 10.200.0.0/16 && $(cfg cluster-pool-ipv4-mask-size) == 24 ]]'
check "each node got its own /24 from 10.200.0.0/16" node_cidrs_ok
section "Cluster"
check "both nodes Ready" '[[ $(kubectl get nodes --no-headers | grep -cw Ready) == 2 ]]'
check "echo and probe Running" 'kubectl wait pod -l "app in (echo,probe)" --for=condition=Ready --timeout=30s'
check "Pod IPs are in 10.200.0.0/16" 'in_pool "$(pod_ip echo)" "$(pod_ip probe)"'
check "probe on the worker, echo on the control plane" '[[ $(pod_node probe) == ckne1-worker && $(pod_node echo) == ckne1-control-plane ]]'
check "probe -> http://echo:8080 prints ok (cross-node)" says_ok
summary
