# Q11 verification (runs on ckne1074)
sts() { kubectl -n orinoco get sts collector -o json; }
audit() { sts | jq '.spec.template.spec.initContainers[]? | select(.name == "audit")'; }
cmdline() { audit | jq -r '((.command // []) + (.args // [])) | join(" ")'; }
caps_minimal() {
  audit | jq -e '
    (.securityContext.capabilities.add // []) as $a
    | ($a | index("NET_ADMIN")) != null
    and ($a - ["NET_ADMIN", "NET_RAW"] | length) == 0
    and (.securityContext.privileged // false) == false'
}
has() { cmdline | grep -qF -- "$1" || { echo "command: $(cmdline)"; return 1; }; }
pod_ready() { kubectl -n orinoco wait pod collector-0 --for=condition=Ready --timeout=120s >/dev/null && sts | jq -e '.status.readyReplicas == 1 and .status.updatedReplicas == 1'; }
sidecar_running() {
  kubectl -n orinoco get pod collector-0 -o json | jq -e '.status.initContainerStatuses[] | select(.name == "audit") | .started == true and .state.running != null'
}
rule_present() {
  kubectl -n orinoco exec collector-0 -c audit -- iptables -S OUTPUT | tee /dev/stderr | grep -qx -- '-A OUTPUT -m conntrack --ctstate NEW -j ACCEPT'
}
events_logged() {
  local l
  l=$(kubectl -n orinoco logs collector-0 -c audit --tail=200)
  grep -E '^\[[0-9]+\.[0-9]+\][[:space:]]+\[NEW\]' <<<"$l" | tail -2 | tee /dev/stderr | grep -q .
}

section "1. Native sidecar 'audit'"
check "initContainer 'audit' exists in the StatefulSet template" '[[ -n $(audit) ]]'
check "it is a native sidecar (restartPolicy: Always)" '[[ $(audit | jq -r .restartPolicy) == Always ]]'
check "it is not a regular container" '! sts | jq -e ".spec.template.spec.containers[] | select(.name == \"audit\")" >/dev/null'
check "image is alpine" '[[ $(audit | jq -r .image) =~ ^(docker\.io/)?(library/)?alpine(:.*)?$ ]]'
check "installs conntrack-tools and iptables via apk" 'has "apk add" && has conntrack-tools && has iptables'
section "2+3. Commands"
check "runs: iptables -I OUTPUT 1 -m conntrack --ctstate NEW -j ACCEPT" 'has "iptables -I OUTPUT 1 -m conntrack --ctstate NEW -j ACCEPT"'
check "runs: conntrack -E -o timestamp" 'has "conntrack -E -o timestamp"'
section "4. Security context"
check "runAsUser: 0" '[[ $(audit | jq -r .securityContext.runAsUser) == 0 ]]'
check "only the needed capability (NET_ADMIN; NET_RAW tolerated), not privileged" caps_minimal
section "Running"
check "Pod collector-0 Ready with the updated template" pod_ready
check "sidecar 'audit' is running" sidecar_running
check "iptables rule active in the Pod's network namespace" rule_present
check "connection events with timestamps are logged to stdout" events_logged
summary
