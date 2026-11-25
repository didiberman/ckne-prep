#!/usr/bin/env bash
# CKNE lab bootstrap. Runs on every VM as systemd unit ckne-bootstrap.service.
#   ROLE=cp       -> kubeadm init, Cilium, then the question's setup.sh
#   ROLE=worker   -> kubeadm join
#   ROLE=terminal -> plain "main terminal" box outside the cluster
# Progress: /var/lib/ckne/status (running:<stage> | ready | failed:<stage>)
# Log:      /var/log/ckne-bootstrap.log
set -Eeuo pipefail

CKNE=/opt/ckne
STATE=/var/lib/ckne
mkdir -p "$STATE"
exec >>/var/log/ckne-bootstrap.log 2>&1

# shellcheck source=/dev/null
source /etc/ckne/env
# shellcheck source=versions.env
source "$CKNE/common/versions.env"
# shellcheck source=lib.sh
source "$CKNE/common/lib.sh"

export DEBIAN_FRONTEND=noninteractive
export KUBECONFIG=/etc/kubernetes/admin.conf
STAGE=init
trap 'echo "failed:$STAGE" > "$STATE/status"; log "FAILED in stage $STAGE (line $LINENO)"' ERR

stage() { STAGE=$1; echo "running:$1" > "$STATE/status"; log "=== stage: $1"; }
done_marker() { [[ -f "$STATE/done-$1" ]]; }
mark() { touch "$STATE/done-$1"; }

ARCH=$(dpkg --print-architecture) # amd64 | arm64

# --------------------------------------------------------------------------
stage network
if ! done_marker network; then
  # Rename the Hetzner private NIC (enp7s0) to enp0s8, like the simulator VMs.
  echo "network: {config: disabled}" > /etc/cloud/cloud.cfg.d/99-ckne-disable-network-config.cfg
  PRIV_IF=$(ip -o -4 addr show | awk -v ip="$NODE_IP" '$4 ~ "^"ip"/" {print $2}' | head -1)
  [[ -n "$PRIV_IF" ]] || { log "no interface with $NODE_IP"; exit 1; }
  if [[ "$PRIV_IF" != enp0s8 ]]; then
    sed -i "s/\b$PRIV_IF\b/enp0s8/g" /etc/netplan/50-cloud-init.yaml
  fi
  if [[ -n "${ALIAS_IPS:-}" ]]; then
    # secondary IPs (Hetzner alias IPs) present on enp0s8, e.g. Q8 egress IP
    python3 - "$ALIAS_IPS" <<'PY'
import sys, yaml
p = "/etc/netplan/50-cloud-init.yaml"
d = yaml.safe_load(open(p))
eth = d["network"]["ethernets"]["enp0s8"]
eth["addresses"] = sorted(set(eth.get("addresses", []) + [a + "/32" for a in sys.argv[1].split()]))
yaml.safe_dump(d, open(p, "w"), default_flow_style=False)
PY
  fi
  chmod 600 /etc/netplan/*.yaml
  netplan generate
  if [[ "$PRIV_IF" != enp0s8 ]]; then
    ip link set "$PRIV_IF" down
    udevadm trigger --action=add --subsystem-match=net
    udevadm settle
  fi
  netplan apply
  retry 30 2 bash -c "ip -4 addr show enp0s8 | grep -q '$NODE_IP/'"

  hostnamectl set-hostname "$NODE_NAME"
  sed -i '/# ckne-lab$/d' /etc/hosts
  sed -i "/\s$NODE_NAME\(\s\|$\)/d" /etc/hosts
  {
    echo "$CP_IP $CP_NAME # ckne-lab"
    for i in $(seq 1 "${WORKERS:-0}"); do echo "192.168.100.$((31 + i)) $CP_NAME-node$i # ckne-lab"; done
    [[ "${TERMINAL:-0}" == 1 ]] && echo "192.168.100.10 terminal # ckne-lab"
  } >> /etc/hosts
  mark network
fi

# --------------------------------------------------------------------------
stage packages
if ! done_marker packages; then
  retry 10 10 apt-get update -q
  retry 5 10 apt-get install -yq --no-install-recommends \
    ca-certificates curl gnupg jq tcpdump conntrack nftables iptables socat ethtool \
    vim nano less bash-completion dnsutils netcat-openbsd tshark python3-yaml git
  mark packages
fi
[[ "$ROLE" == terminal ]] && { mark all; echo ready > "$STATE/status"; log "terminal ready"; exit 0; }

# --------------------------------------------------------------------------
stage kubernetes-packages
if ! done_marker k8s-packages; then
  swapoff -a; sed -i '/\sswap\s/d' /etc/fstab
  cat > /etc/modules-load.d/ckne.conf <<'EOF'
overlay
br_netfilter
nf_conntrack
nf_tables
nft_compat
nft_chain_nat
nft_redir
nf_nat
xt_conntrack
xt_REDIRECT
ip_tables
iptable_filter
iptable_nat
iptable_mangle
iptable_raw
wireguard
EOF
  while read -r m; do modprobe "$m" || log "warn: modprobe $m failed"; done < /etc/modules-load.d/ckne.conf
  cat > /etc/sysctl.d/99-ckne.conf <<'EOF'
net.ipv4.ip_forward = 1
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
fs.inotify.max_user_instances = 8192
fs.inotify.max_user_watches = 1048576
EOF
  sysctl --system >/dev/null

  install -m 0755 -d /etc/apt/keyrings
  retry 5 5 curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
  echo "deb [arch=$ARCH signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release; echo "$VERSION_CODENAME") stable" \
    > /etc/apt/sources.list.d/docker.list
  retry 5 5 curl -fsSL "https://pkgs.k8s.io/core:/stable:/v$K8S_MINOR/deb/Release.key" | gpg --dearmor --yes -o /etc/apt/keyrings/kubernetes.gpg
  echo "deb [signed-by=/etc/apt/keyrings/kubernetes.gpg] https://pkgs.k8s.io/core:/stable:/v$K8S_MINOR/deb/ /" \
    > /etc/apt/sources.list.d/kubernetes.list
  retry 10 10 apt-get update -q
  KPKG=$(apt-cache madison kubeadm | awk -v v="$K8S_VERSION" '$3 ~ "^"v"-" {print $3; exit}')
  [[ -n "$KPKG" ]] || { log "kubeadm $K8S_VERSION not found in apt"; exit 1; }
  retry 5 10 apt-get install -yq containerd.io "kubeadm=$KPKG" "kubelet=$KPKG" "kubectl=$KPKG"
  apt-mark hold kubeadm kubelet kubectl containerd.io

  containerd config default > /etc/containerd/config.toml
  sed -i 's/SystemdCgroup = false/SystemdCgroup = true/' /etc/containerd/config.toml
  grep -q 'SystemdCgroup = true' /etc/containerd/config.toml || { log "could not enable SystemdCgroup"; exit 1; }
  # Docker Hub pulls go through Google's mirror first (avoids anonymous rate limits)
  mkdir -p /etc/containerd/certs.d/docker.io
  cat > /etc/containerd/certs.d/docker.io/hosts.toml <<'EOF'
server = "https://registry-1.docker.io"

[host."https://mirror.gcr.io"]
  capabilities = ["pull", "resolve"]
EOF
  systemctl restart containerd
  systemctl enable --now kubelet
  cat > /etc/crictl.yaml <<'EOF'
runtime-endpoint: unix:///run/containerd/containerd.sock
image-endpoint: unix:///run/containerd/containerd.sock
EOF
  mark k8s-packages
fi

# --------------------------------------------------------------------------
if [[ "$ROLE" == worker ]]; then
  stage join
  if ! done_marker join; then
    retry 120 5 bash -c "curl -sk --max-time 3 https://$CP_IP:6443/livez >/dev/null"
    cat > /etc/ckne/kubeadm-join.yaml <<EOF
apiVersion: kubeadm.k8s.io/v1beta4
kind: JoinConfiguration
discovery:
  bootstrapToken:
    apiServerEndpoint: "$CP_IP:6443"
    token: "$KUBEADM_TOKEN"
    unsafeSkipCAVerification: true
nodeRegistration:
  name: "$NODE_NAME"
  kubeletExtraArgs:
  - name: node-ip
    value: "$NODE_IP"
EOF
    retry 10 15 kubeadm join --config /etc/ckne/kubeadm-join.yaml
    mark join
  fi
  mark all; echo ready > "$STATE/status"; log "worker ready"; exit 0
fi

# --------------------------------------------------------------------------
stage tools
if ! done_marker tools; then
  tmp=$(mktemp -d)
  retry 5 5 curl -fsSL "https://get.helm.sh/helm-$HELM_VERSION-linux-$ARCH.tar.gz" -o "$tmp/helm.tgz"
  tar -xzf "$tmp/helm.tgz" -C "$tmp" && install -m 0755 "$tmp/linux-$ARCH/helm" /usr/local/bin/helm
  retry 5 5 curl -fsSL "https://github.com/cilium/cilium-cli/releases/download/$CILIUM_CLI_VERSION/cilium-linux-$ARCH.tar.gz" -o "$tmp/cilium.tgz"
  tar -xzf "$tmp/cilium.tgz" -C /usr/local/bin cilium
  retry 5 5 curl -fsSL "https://github.com/cilium/hubble/releases/download/$HUBBLE_VERSION/hubble-linux-$ARCH.tar.gz" -o "$tmp/hubble.tgz"
  tar -xzf "$tmp/hubble.tgz" -C /usr/local/bin hubble
  rm -rf "$tmp"
  mark tools
fi

# --------------------------------------------------------------------------
stage kubeadm-init
if ! done_marker kubeadm-init; then
  cat > /etc/ckne/kubeadm-init.yaml <<EOF
apiVersion: kubeadm.k8s.io/v1beta4
kind: InitConfiguration
bootstrapTokens:
- token: "$KUBEADM_TOKEN"
  ttl: "48h"
localAPIEndpoint:
  advertiseAddress: "$CP_IP"
nodeRegistration:
  name: "$NODE_NAME"
  taints: []
  kubeletExtraArgs:
  - name: node-ip
    value: "$CP_IP"
skipPhases:
- addon/kube-proxy
---
apiVersion: kubeadm.k8s.io/v1beta4
kind: ClusterConfiguration
kubernetesVersion: "v$K8S_VERSION"
controlPlaneEndpoint: "$CP_IP:6443"
networking:
  podSubnet: 10.244.0.0/16
  serviceSubnet: 10.96.0.0/12
  dnsDomain: cluster.local
apiServer:
  certSANs: ["$CP_IP", "$CP_NAME", "${PUBLIC_IP:-$CP_IP}"]
EOF
  retry 3 20 kubeadm init --config /etc/ckne/kubeadm-init.yaml --upload-certs
  mkdir -p /root/.kube && cp /etc/kubernetes/admin.conf /root/.kube/config
  mark kubeadm-init
fi

# --------------------------------------------------------------------------
stage cilium
if ! done_marker cilium; then
  sed "s/__CP_IP__/$CP_IP/g" "$CKNE/common/cilium-values.yaml" > /etc/ckne/cilium-values.base.yaml
  if [[ -f "$CKNE/q/cilium-values.yaml" ]]; then
    python3 - /etc/ckne/cilium-values.base.yaml "$CKNE/q/cilium-values.yaml" > /etc/ckne/cilium-values.yaml <<'PY'
import sys, yaml
def merge(a, b):
    for k, v in b.items():
        a[k] = merge(a[k], v) if isinstance(v, dict) and isinstance(a.get(k), dict) else v
    return a
base = yaml.safe_load(open(sys.argv[1]))
print(yaml.safe_dump(merge(base, yaml.safe_load(open(sys.argv[2])) or {}), sort_keys=False, default_flow_style=False), end="")
PY
  else
    cp /etc/ckne/cilium-values.base.yaml /etc/ckne/cilium-values.yaml
  fi
  retry 5 5 helm repo add cilium https://helm.cilium.io/ --force-update
  retry 5 5 helm repo update
  retry 3 30 helm upgrade --install cilium cilium/cilium --version "$CILIUM_VERSION" \
    -n kube-system -f /etc/ckne/cilium-values.yaml --wait --timeout 10m
  mark cilium
fi

# --------------------------------------------------------------------------
stage cluster-ready
expected=$((1 + ${WORKERS:-0}))
retry 120 5 bash -c "[[ \$(kubectl get nodes --no-headers 2>/dev/null | grep -cw Ready) -ge $expected ]]"
kubectl -n kube-system rollout status ds/cilium --timeout=10m
kubectl -n kube-system rollout status deploy/coredns --timeout=10m
retry 60 5 cilium status --wait --wait-duration 5m >/dev/null

# --------------------------------------------------------------------------
stage shell
if ! done_marker shell; then
  cat > /etc/profile.d/ckne.sh <<'EOF'
export KUBECONFIG=/root/.kube/config
alias k=kubectl
source <(kubectl completion bash) 2>/dev/null
complete -o default -F __start_kubectl k
source <(helm completion bash) 2>/dev/null
source <(cilium completion bash) 2>/dev/null
source <(hubble completion bash) 2>/dev/null
export do="--dry-run=client -o yaml"
EOF
  grep -q profile.d/ckne.sh /root/.bashrc || echo 'source /etc/profile.d/ckne.sh' >> /root/.bashrc
  cat > /root/.ssh/config <<'EOF'
Host *
  StrictHostKeyChecking accept-new
  UserKnownHostsFile /root/.ssh/known_hosts
EOF
  [[ -f /etc/ckne/id_ed25519 ]] && install -m 0600 /etc/ckne/id_ed25519 /root/.ssh/id_ed25519
  mark shell
fi

# --------------------------------------------------------------------------
stage question-setup
if ! done_marker question-setup; then
  mkdir -p /course
  if [[ -f "$CKNE/q/setup.sh" ]]; then
    (cd "$CKNE/q" && bash ./setup.sh)
  fi
  mark question-setup
fi

mark all
echo ready > "$STATE/status"
log "lab $LAB ready"
