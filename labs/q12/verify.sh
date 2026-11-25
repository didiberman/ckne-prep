# Q12 verification (runs on ckne4619)
route() { kubectl -n elbe get httproute llm-route -o json; }
parent_ok() { route | jq -e 'any(.spec.parentRefs[]; .name == "inference-gateway" and ((.namespace // "elbe") == "elbe"))'; }
backend_ok() {
  route | jq -e '[.spec.rules[].backendRefs[]] as $b | ($b | length) == 1 and $b[0].kind == "InferencePool" and $b[0].group == "inference.networking.k8s.io" and $b[0].name == "vllm-sim"'
}
all_traffic() {
  route | jq -e '.spec.rules | length == 1 and ((.[0].matches // [{"path":{"type":"PathPrefix","value":"/"}}]) | all((.path.value // "/") == "/" and (.path.type // "PathPrefix") == "PathPrefix"))'
}
route_status() {
  route | jq -e '[.status.parents[]? | select(.parentRef.name == "inference-gateway") | .conditions[] | select(.type == "Accepted" or .type == "ResolvedRefs") | .status] | length == 2 and all(. == "True")'
}
obj() { kubectl -n elbe get inferenceobjective chat-high -o json; }
completion_file() {
  python3 - <<'PY'
import json, sys
d = json.load(open("/course/12/completion.json"))
ok = isinstance(d.get("choices"), list) and len(d["choices"]) > 0 and "text" in d["choices"][0]
print("model:", d.get("model"), "choices:", len(d.get("choices") or []))
sys.exit(0 if ok else 1)
PY
}
live_request() {
  local out
  out=$(curl -s -m 20 -X POST -H "Content-Type: application/json" -d @/course/12/payload.json ckne4619:30012/v1/completions)
  echo "${out:0:200}"
  jq -e '.choices | length > 0' <<<"$out" >/dev/null
}

section "1. HTTPRoute llm-route"
check "HTTPRoute llm-route exists in elbe" 'route >/dev/null'
check "attaches to Gateway inference-gateway" parent_ok
check "sends all traffic (path prefix /)" all_traffic
check "single backendRef: InferencePool vllm-sim (group inference.networking.k8s.io)" backend_ok
check "route is Accepted and ResolvedRefs" route_status
section "2. InferenceObjective chat-high"
check "InferenceObjective chat-high exists in elbe" 'obj >/dev/null'
check "priority is 10" '[[ $(obj | jq .spec.priority) == 10 ]]'
check "poolRef points at InferencePool vllm-sim" 'obj | jq -e ".spec.poolRef.name == \"vllm-sim\" and ((.spec.poolRef.group // \"inference.networking.k8s.io\") == \"inference.networking.k8s.io\")"'
section "3. Completion"
check "/course/12/completion.json is a completion response" completion_file
check "a live request through ckne4619:30012 returns a completion" live_request
summary
