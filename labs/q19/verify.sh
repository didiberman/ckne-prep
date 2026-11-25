# Q19 verification (runs on ckne8532)
corefile() { kubectl -n kube-system get cm coredns -o jsonpath='{.data.Corefile}'; }
main_block() { corefile | awk '/^\.:53[[:space:]]*\{/{f=1} f{print} f&&/^\}/{exit}'; }
has_log() { main_block | grep -Eq '^[[:space:]]+log([[:space:]]|$)'; }
has_rewrite() {
  local r
  r=$(main_block | grep -A3 -E '^[[:space:]]+rewrite')
  echo "$r"
  grep -q 'legacy-api' <<<"$r" && grep -Eq '(^|[^-])api\\?\.indus' <<<"$r"
}
rest_kept() {
  python3 - <<'PY'
import subprocess, re
orig = open("/var/lib/ckne/q19-corefile.orig").read()
cur = subprocess.check_output(["kubectl", "-n", "kube-system", "get", "cm", "coredns", "-o", "jsonpath={.data.Corefile}"], text=True)
norm = lambda s: [l.strip() for l in s.splitlines() if l.strip() and not re.match(r"\s*(log|rewrite|name |answer |\})\b", l.strip())]
missing = [l for l in norm(orig) if l not in norm(cur)]
print("missing original lines:", missing or "none")
raise SystemExit(1 if missing else 0)
PY
}
API_IP=$(kubectl -n indus get svc api -o jsonpath='{.spec.clusterIP}')
resolves() { kubectl -n indus exec deploy/dashboard -- dig +short +search legacy-api.indus | tee /dev/stderr | grep -qx "$API_IP"; }
fqdn() { dig +short @10.96.0.10 legacy-api.indus.svc.cluster.local | grep -qx "$API_IP"; }
dashboard_works() { kubectl -n indus exec deploy/dashboard -- curl -s -m 3 http://legacy-api.indus/v1/status | grep -q 'Name: indus-api'; }
others_ok() { dig +short @10.96.0.10 kubernetes.default.svc.cluster.local | grep -qx 10.96.0.1 && dig +short @10.96.0.10 api.indus.svc.cluster.local | grep -qx "$API_IP"; }
logs_on() {
  local p
  p=$(kubectl -n kube-system get pods -l k8s-app=kube-dns -o name | head -1)
  dig +short @10.96.0.10 ckne-verify-probe.indus.svc.cluster.local >/dev/null; sleep 3
  kubectl -n kube-system logs -l k8s-app=kube-dns --tail=200 --prefix=false | grep -q 'ckne-verify-probe'
}
log_file() {
  python3 - <<'PY'
import re
lines = [l for l in open("/course/19/coredns.log").read().splitlines() if l.strip()]
pat = re.compile(r'"(A|AAAA|ANY|SRV|CNAME) IN (legacy-)?api\.indus\.svc\.cluster\.local\. ')
bad = [l for l in lines if not pat.search(l)]
legacy = [l for l in lines if "legacy-api.indus" in l]
print("lines:", len(lines), "mentioning legacy-api:", len(legacy))
for b in bad[:5]: print("not a rewritten-query log line:", b[:200])
raise SystemExit(0 if lines and legacy and not bad else 1)
PY
}

section "1. Query logging"
check "log plugin enabled in the .:53 server block" has_log
check "CoreDNS actually logs queries" logs_on
section "2. Rewrite"
check "rewrite rule legacy-api.indus.svc.cluster.local -> api.indus.svc.cluster.local" has_rewrite
check "rest of the Corefile unchanged" rest_kept
check "CoreDNS Pods Ready" 'kubectl -n kube-system rollout status deploy/coredns --timeout=60s'
check "legacy-api.indus.svc.cluster.local resolves to Service api ($API_IP)" fqdn
check "dashboard resolves legacy-api.indus to Service api" resolves
check "dashboard's calls to legacy-api.indus succeed" dashboard_works
check "other names still resolve" others_ok
check "Deployment dashboard unchanged" 'unchanged q19-dashboard deploy dashboard -n indus'
section "3. /course/19/coredns.log"
check "file exists" '[[ -s /course/19/coredns.log ]]'
check "contains only CoreDNS log lines of the rewritten queries" log_file
summary
