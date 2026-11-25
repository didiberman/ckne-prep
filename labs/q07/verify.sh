# Q7 verification (runs on ckne4619)
gw() { kubectl -n envoy-gateway get gateway eg -o json; }
listener() { gw | jq '.spec.listeners[] | select(.protocol == "HTTP")'; }
only_grpc_kinds() {
  listener | jq -e '(.allowedRoutes.kinds | length) == 1 and .allowedRoutes.kinds[0].kind == "GRPCRoute" and ((.allowedRoutes.kinds[0].group // "gateway.networking.k8s.io") == "gateway.networking.k8s.io")'
}
supported_kinds() { gw | jq -e '[.status.listeners[] | select(.name == "http") | .supportedKinds[].kind] == ["GRPCRoute"]'; }
route() { kubectl -n mekong get grpcroute -o json | jq '[.items[] | select(any(.spec.parentRefs[]; .name == "eg"))][0]'; }
route_refs() {
  route | jq -e 'any(.spec.rules[].backendRefs[]?; .name == "grpc-echo-svc" and .port == 9000)'
}
route_status() {
  route | jq -e '[.status.parents[].conditions[] | select(.type == "Accepted" or .type == "ResolvedRefs") | .status] | length == 2 and all(. == "True")'
}
nodeport() {
  kubectl -n envoy-gateway-system get svc -l gateway.envoyproxy.io/owning-gateway-name=eg,gateway.envoyproxy.io/owning-gateway-namespace=envoy-gateway \
    -o jsonpath='{.items[0].spec.ports[?(@.port==80)].nodePort}'
}
grpc_ping() {
  local np out
  np=$(nodeport); echo "gateway NodePort: $np"
  out=$(grpcurl -plaintext -max-time 5 "ckne4619:$np" yages.Echo.Ping 2>&1); echo "$out"
  grep -q '"text": "pong"' <<<"$out"
}
http_rejected() {
  # an HTTPRoute must not be accepted by the listener anymore
  kubectl apply -f - >/dev/null <<'YAML'
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata: {name: ckne-verify-probe, namespace: envoy-gateway}
spec:
  parentRefs: [{name: eg}]
  rules: [{backendRefs: [{name: dummy, port: 80}]}]
YAML
  sleep 5
  local s
  s=$(kubectl -n envoy-gateway get httproute ckne-verify-probe -o jsonpath='{.status.parents[0].conditions[?(@.type=="Accepted")].status}')
  kubectl -n envoy-gateway delete httproute ckne-verify-probe --wait=false >/dev/null
  echo "probe HTTPRoute Accepted=$s"; [[ "$s" == False ]]
}

section "1. Listener allowedRoutes"
check "HTTP listener allowedRoutes.kinds is exactly [GRPCRoute]" only_grpc_kinds
check "listener status supportedKinds is [GRPCRoute]" supported_kinds
check "an HTTPRoute is no longer accepted by the listener" http_rejected
section "2. GRPCRoute in mekong"
check "a GRPCRoute in mekong attaches to Gateway eg" '[[ $(route) != null ]]'
check "it routes to grpc-echo-svc:9000" route_refs
check "route is Accepted and ResolvedRefs" route_status
check "grpcurl via the gateway NodePort returns pong" grpc_ping
summary
