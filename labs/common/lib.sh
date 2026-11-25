#!/usr/bin/env bash
# Helpers shared by bootstrap.sh and every question's setup.sh (run on the lab VM).

log() { printf '[%s] %s\n' "$(date -u +%H:%M:%S)" "$*"; }

# retry <attempts> <sleep-seconds> <command...>
retry() {
  local n=$1 s=$2 i
  shift 2
  for ((i = 1; i <= n; i++)); do
    if "$@"; then return 0; fi
    ((i < n)) && sleep "$s"
  done
  log "retry: giving up after $n attempts: $*"
  return 1
}

# wait_until <timeout-seconds> <command...>
wait_until() {
  local t=$1 start
  shift
  start=$(date +%s)
  until "$@" >/dev/null 2>&1; do
    if (($(date +%s) - start > t)); then
      log "wait_until: timeout after ${t}s: $*"
      return 1
    fi
    sleep 3
  done
}

# rollout <namespace> <kind/name> [timeout]
rollout() { kubectl -n "$1" rollout status "$2" --timeout="${3:-600s}"; }

# wait for every pod in a namespace to be Ready
pods_ready() { kubectl -n "$1" wait pod --all --for=condition=Ready --timeout="${2:-600s}"; }

# kubectl apply from stdin with retries (CRDs/webhooks may lag)
kapply() {
  local f
  f=$(mktemp)
  cat > "$f"
  retry 20 6 kubectl apply -f "$f"
  rm -f "$f"
}

# Store a snapshot of resources so verify.sh can detect forbidden changes.
# baseline <name> <kubectl get args...>
baseline() {
  local name=$1
  shift
  mkdir -p /var/lib/ckne/baseline
  kubectl get "$@" -o json | python3 -c '
import json, sys
d = json.load(sys.stdin)
items = d.get("items", [d])
out = {}
for i in items:
    m = i["metadata"]
    key = "%s/%s/%s" % (i["kind"], m.get("namespace", ""), m["name"])
    spec = i.get("spec", i.get("data", {}))
    out[key] = {"spec": spec, "labels": m.get("labels", {}), "uid": m["uid"]}
json.dump(out, sys.stdout, sort_keys=True)
' > "/var/lib/ckne/baseline/$name.json"
}

# Pre-pull an image on this node (best effort; speeds up the learner's first try)
prepull() { for i in "$@"; do retry 3 5 crictl pull "$i" >/dev/null || log "warn: prepull $i failed"; done; }

# ---------------------------------------------------------------- installers
# (all rely on versions.env being sourced)

install_gateway_api_crds() { # standard channel
  retry 5 5 kubectl apply --server-side -f \
    "https://github.com/kubernetes-sigs/gateway-api/releases/download/$GATEWAY_API_VERSION/standard-install.yaml"
  kubectl wait --for=condition=Established crd/gateways.gateway.networking.k8s.io --timeout=120s
}

install_istioctl() {
  local tmp arch
  arch=$(dpkg --print-architecture)
  tmp=$(mktemp -d)
  retry 5 5 curl -fsSL "https://github.com/istio/istio/releases/download/$ISTIO_VERSION/istioctl-$ISTIO_VERSION-linux-$arch.tar.gz" -o "$tmp/istioctl.tgz"
  tar -xzf "$tmp/istioctl.tgz" -C /usr/local/bin istioctl
  rm -rf "$tmp"
  echo 'source <(istioctl completion bash) 2>/dev/null' >> /etc/profile.d/ckne.sh
}

install_envoy_gateway() {
  retry 5 10 helm upgrade --install eg oci://docker.io/envoyproxy/gateway-helm --version "$ENVOY_GATEWAY_VERSION" \
    -n envoy-gateway-system --create-namespace --wait --timeout 10m
  kubectl -n envoy-gateway-system rollout status deploy/envoy-gateway --timeout=300s
}

# Cilium LB-IPAM pool so LoadBalancer Services get an address: lb_pool <name> <start> <stop>
lb_pool() {
  kapply <<YAML
apiVersion: cilium.io/v2
kind: CiliumLoadBalancerIPPool
metadata:
  name: $1
spec:
  blocks:
  - start: "$2"
    stop: "$3"
YAML
}

install_grpcurl() {
  local tmp arch
  arch=$(uname -m); [[ $arch == aarch64 ]] && arch=arm64
  tmp=$(mktemp -d)
  retry 5 5 curl -fsSL "https://github.com/fullstorydev/grpcurl/releases/download/v$GRPCURL_VERSION/grpcurl_${GRPCURL_VERSION}_linux_${arch}.tar.gz" -o "$tmp/g.tgz"
  tar -xzf "$tmp/g.tgz" -C /usr/local/bin grpcurl
  rm -rf "$tmp"
}
