# Q1 verification (runs on ckne1074 after common/verify-lib.sh)

values_file_enables() {
  python3 - <<'PY'
import sys, yaml
d = yaml.safe_load(open("/course/1/values.yaml")) or {}
v = (d.get("bpf") or {}).get("lbAlgorithmAnnotation")
print("bpf.lbAlgorithmAnnotation =", v)
sys.exit(0 if v in (True, "true") else 1)
PY
}
values_file_kept() {
  python3 - <<'PY'
import sys, yaml
d = yaml.safe_load(open("/course/1/values.yaml")) or {}
ok = d.get("kubeProxyReplacement") in (True, "true") and (d.get("ipam") or {}).get("mode") == "cluster-pool" \
     and (d.get("bpf") or {}).get("masquerade") in (True, "true") and d.get("k8sServiceHost")
print("original keys present:", bool(ok))
sys.exit(0 if ok else 1)
PY
}
release_enables() { helm get values cilium -n kube-system -o json | jq -e '.bpf.lbAlgorithmAnnotation == true'; }
release_kept() { helm get values cilium -n kube-system -o json | jq -e '.kubeProxyReplacement == true and .ipam.mode == "cluster-pool" and .bpf.masquerade == true and (.devices | length) == 2'; }
configmap_enables() { [[ $(kubectl -n kube-system get cm cilium-config -o jsonpath='{.data.bpf-lb-algorithm-annotation}') == true ]]; }
annotated() { [[ $(kubectl -n rhine get svc backend-svc -o jsonpath='{.metadata.annotations.service\.cilium\.io/lb-algorithm}') == maglev ]]; }
maglev_programmed() {
  local p ids tables id
  for p in $(kubectl -n kube-system get pods -l k8s-app=cilium -o name); do
    ids=$(kubectl -n kube-system exec "$p" -c cilium-agent -- cilium-dbg service list -o json |
      jq -r '.[] | select(.spec.flags.name == "backend-svc" and .spec.flags.namespace == "rhine" and .spec.flags.type == "ClusterIP") | .spec.id')
    [[ -n "$ids" ]] || { echo "$p: backend-svc not in service list"; return 1; }
    tables=$(kubectl -n kube-system exec "$p" -c cilium-agent -- cilium-dbg bpf lb maglev list | awk '{print $1}')
    for id in $ids; do
      grep -q "^\[$id\]/" <<<"$tables" || { echo "$p: no maglev lookup table for service id $id"; return 1; }
    done
  done
}
svc_works() { curl -s -m 5 "http://$(kubectl -n rhine get svc backend-svc -o jsonpath='{.spec.clusterIP}')" | grep -q Hostname; }

section "1. Helm values"
check "/course/1/values.yaml enables bpf.lbAlgorithmAnnotation" values_file_enables
check "/course/1/values.yaml still has the original settings" values_file_kept
check "Cilium Helm release has bpf.lbAlgorithmAnnotation=true (file was applied)" release_enables
check "Cilium Helm release kept the existing values" release_kept
check "cilium-config: bpf-lb-algorithm-annotation=true" configmap_enables
check "Cilium agents rolled out and Ready" 'kubectl -n kube-system rollout status ds/cilium --timeout=60s'

section "2. Service backend-svc"
check "backend-svc has annotation service.cilium.io/lb-algorithm=maglev" annotated
check "backend-svc is still type NodePort" '[[ $(kubectl -n rhine get svc backend-svc -o jsonpath={.spec.type}) == NodePort ]]'
check "agents programmed a Maglev table for backend-svc (running with new config)" maglev_programmed
check "backend-svc still serves traffic" svc_works
summary
