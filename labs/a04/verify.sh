# A-04 verification (runs on ckne-taska-04)
route() { kubectl -n model-serving get httproute chat -o json; }
GW=$(kubectl -n model-serving get gateway llm-gateway -o jsonpath='{.status.addresses[0].value}')
replicas() { # one x-inference-pod value per request (6 identical prompts)
  local i
  for i in 1 2 3 4 5 6; do
    curl -s -m 20 -D - -o /dev/null "http://$GW/v1/chat/completions" -H 'Content-Type: application/json' \
      -d @/root/exam/task4/prompt.json | tr -d '\r' | awk -F': ' 'tolower($1) == "x-inference-pod" {print $2}'
  done
}
sticky() {
  local r
  r=$(replicas)
  echo "$r"
  [[ $(wc -l <<<"$r") == 6 ]] || return 1
  [[ $(tail -n 5 <<<"$r" | sort -u | wc -l) == 1 ]]
}

section "HTTPRoute chat"
check "the original route was changed, not replaced (same object)" '[[ $(route | jq -r .metadata.uid) == $(jq -r ".[].uid" /var/lib/ckne/baseline/route.json) ]]'
check "no other HTTPRoute in model-serving" '[[ $(kubectl -n model-serving get httproute -o name) == httproute.gateway.networking.k8s.io/chat ]]'
check "backend is InferencePool chat-model (group inference.networking.k8s.io)" 'route | jq -e "[.spec.rules[].backendRefs[]] | length == 1 and .[0].kind == \"InferencePool\" and .[0].group == \"inference.networking.k8s.io\" and .[0].name == \"chat-model\""'
check "still attached to llm-gateway, Accepted and ResolvedRefs" 'route | jq -e "[.status.parents[]? | select(.parentRef.name == \"llm-gateway\") | .conditions[] | select(.type == \"Accepted\" or .type == \"ResolvedRefs\") | .status] | length == 2 and all(. == \"True\")"'
section "Requests through the Gateway ($GW)"
check "same prompt 6x: after the first, always the same replica" sticky
section "Constraints"
check "InferencePool, Endpoint Picker and model servers unchanged" 'unchanged serving -n model-serving deploy/chat-model deploy/chat-model-epp inferencepool/chat-model'
summary
