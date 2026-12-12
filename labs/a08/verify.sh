# A-08 verification (runs on ckne-taska-08)
answers_ok() { local i o; for i in 1 2 3; do o=$(kubectl exec deploy/client -- curl -s --max-time 5 backend:8080 2>/dev/null); [[ $o == ok ]] && return 0; sleep 2; done; echo "got '$o'"; return 1; }
no_drop() { ! iptables-save -t filter | grep -E -- '--dport 8080.*-j (DROP|REJECT)'; }
nothing_added() { # every non-kube-proxy filter rule must already have existed (removed rules are fine)
  local added
  added=$(comm -13 /var/lib/ckne/baseline/filter.rules <(iptables-save -t filter | grep '^-A' | grep -v KUBE- | sort))
  [[ -z $added ]] || { echo "new rules:"; echo "$added"; return 1; }
}

section "Connectivity"
check "client -> backend:8080 answers ok" answers_ok
section "Root cause"
check "no iptables rule drops/rejects port 8080 any more" no_drop
check "no workaround rules added to the filter table" nothing_added
check "pods and Service unchanged" 'unchanged workloads -n default deploy/backend deploy/client svc/backend'
summary
