#!/usr/bin/env bash
# Shared helpers for labs/qNN/verify.sh. The ./lab script streams this file
# followed by the question's verify.sh to the control-plane node over SSH.
set -uo pipefail
export KUBECONFIG=/root/.kube/config
export PATH=$PATH:/usr/local/bin

if [[ -t 1 || "${CKNE_COLOR:-}" == 1 ]]; then
  G=$'\e[32m' R=$'\e[31m' Y=$'\e[33m' B=$'\e[1m' N=$'\e[0m'
else
  G="" R="" Y="" B="" N=""
fi
CKNE_PASS=0
CKNE_FAIL=0
CKNE_FAILED=()

section() { printf '\n%s== %s ==%s\n' "$B" "$*" "$N"; }

# check "<description>" '<bash code>'   -> PASS if the code exits 0
check() {
  local desc=$1 code=$2 out rc
  # subshell: sees the verify script's functions AND variables and cannot exit the grader.
  # No pipefail: "big-output | grep -q" would otherwise fail on SIGPIPE.
  out=$( (set +eu +o pipefail; eval "$code") 2>&1)
  rc=$?
  if ((rc == 0)); then
    CKNE_PASS=$((CKNE_PASS + 1))
    printf '  %sPASS%s %s\n' "$G" "$N" "$desc"
  else
    CKNE_FAIL=$((CKNE_FAIL + 1))
    CKNE_FAILED+=("$desc")
    printf '  %sFAIL%s %s\n' "$R" "$N" "$desc"
    [[ -n "$out" ]] && printf '%s\n' "$out" | tail -n "${CKNE_FAIL_LINES:-6}" | sed "s/^/       ${Y}|${N} /"
  fi
  return 0
}

info() { printf '  %s..%s %s\n' "$Y" "$N" "$*"; }

summary() {
  local total=$((CKNE_PASS + CKNE_FAIL))
  echo
  if ((CKNE_FAIL == 0)); then
    printf '%sRESULT: PASS%s (%d/%d checks)\n' "$G$B" "$N" "$CKNE_PASS" "$total"
    exit 0
  fi
  printf '%sRESULT: FAIL%s (%d/%d checks passed)\n' "$R$B" "$N" "$CKNE_PASS" "$total"
  exit 1
}

# ------------------------------------------------------------ helpers
# jsonpath shortcut: kget <ns> <resource> <jsonpath>
kget() { kubectl -n "$1" get "$2" -o "jsonpath=$3" 2>/dev/null; }

# kjson <ns> <resource>  -> prints JSON
kjson() { kubectl -n "$1" get "$2" -o json; }

# http code of a curl run inside a workload: kcode <ns> <deploy/x|sts/x|pod> <curl args...>
kcode() {
  local ns=$1 target=$2
  shift 2
  kubectl -n "$ns" exec "$target" -- curl -s -o /dev/null -w '%{http_code}' -m "${CURL_TIMEOUT:-5}" "$@" 2>/dev/null
}

# succeeds if curl inside the workload connects and gets any HTTP response
kreach() {
  local ns=$1 target=$2
  shift 2
  local c
  c=$(kcode "$ns" "$target" "$@")
  [[ "$c" =~ ^[1-5][0-9][0-9]$ ]]
}

# compare current resources against a snapshot taken by setup.sh's `baseline`
unchanged() {
  local name=$1
  shift
  local f=/var/lib/ckne/baseline/$name.json
  [[ -f "$f" ]] || { echo "no baseline $f"; return 1; }
  kubectl get "$@" -o json | python3 -c '
import json, sys
base = json.load(open(sys.argv[1]))
d = json.load(sys.stdin)
items = d.get("items", [d])
cur = {}
for i in items:
    m = i["metadata"]
    key = "%s/%s/%s" % (i["kind"], m.get("namespace", ""), m["name"])
    cur[key] = {"spec": i.get("spec", i.get("data", {})), "labels": m.get("labels", {}), "uid": m["uid"]}
bad = []
for k, v in base.items():
    if k not in cur: bad.append("deleted: " + k)
    elif cur[k]["uid"] != v["uid"]: bad.append("recreated: " + k)
    elif cur[k]["spec"] != v["spec"] or cur[k]["labels"] != v["labels"]: bad.append("modified: " + k)
for k in cur:
    if k not in base: bad.append("added: " + k)
print("\n".join(bad))
sys.exit(1 if bad else 0)
' "$f"
}

# cilium agent pod running on a node
cilium_pod_on() {
  kubectl -n kube-system get pods -l k8s-app=cilium --field-selector "spec.nodeName=$1" -o jsonpath='{.items[0].metadata.name}'
}
