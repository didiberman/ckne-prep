#!/usr/bin/env bash
# CKNE lab bootstrap. Runs on every VM as systemd unit ckne-bootstrap.service.
#   ROLE=cp       -> kubeadm init, Cilium, then the question's setup.sh
#   ROLE=worker   -> kubeadm join
#   ROLE=terminal -> plain "main terminal" box outside the cluster
# Per-lab options in labs/<id>/lab.env (optional):
#   CNI=cilium|none|bridge   none: the learner installs the CNI; bridge: plain bridge CNI, no Cilium
#   KUBE_PROXY=0|1           1: keep kube-proxy (default: Cilium kube-proxy replacement)
# Optional labs/<id>/pre-cilium.sh runs after kubeadm init, before the CNI (e.g. CRDs, extra NICs).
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
CNI=cilium
KUBE_PROXY=0
# shellcheck source=/dev/null
[[ -f "$CKNE/q/lab.env" ]] && source "$CKNE/q/lab.env"
[[ "$CNI" == cilium ]] || KUBE_PROXY=1   # without Cilium something has to implement Services

export DEBIAN_FRONTEND=noninteractive
export KUBECONFIG=/etc/kubernetes/admin.conf
STAGE=init
trap 'echo "failed:$STAGE" > "$STATE/status"; log "FAILED in stage $STAGE (line $LINENO)"' ERR
# also catch explicit "exit 1" (does not fire ERR)
# shellcheck disable=SC2154
trap 'rc=$?; if ((rc != 0)) && ! grep -q "^failed" "$STATE/status" 2>/dev/null; then echo "failed:$STAGE" > "$STATE/status"; log "FAILED in stage $STAGE (exit $rc)"; fi' EXIT

stage() { STAGE=$1; echo "running:$1" > "$STATE/status"; log "=== stage: $1"; }
done_marker() { [[ -f "$STATE/done-$1" ]]; }
mark() { touch "$STATE/done-$1"; }

ARCH=$(dpkg --print-architecture) # amd64 | arm64

# --------------------------------------------------------------------------
stage network
if ! done_marker network; then
  if [[ "${CKNE_LOCAL:-0}" == 1 ]]; then
  # local VMs (labs/local/lab-local): enp0s8 is a VXLAN between the VMs, set up before we start
  ip -4 addr show enp0s8 | grep -q "$NODE_IP/" || { log "local mode: enp0s8 has no $NODE_IP"; exit 1; }
  ip -br addr show enp0s8
  else # Hetzner
  # Configure the Hetzner private NIC ourselves as "enp0s8" (like the simulator VMs).
  # The private network may be attached after cloud-init rendered netplan, so the
  # MAC comes from the metadata service instead of the running config.
  # cloud-init must not touch networking again: its udev hotplug hook re-renders netplan
  # (and drops our config) whenever a NIC event fires, e.g. during the rename below.
  printf 'network: {config: disabled}\nupdates: {network: {when: []}}\n' > /etc/cloud/cloud.cfg.d/99-ckne-disable-network-config.cfg
  rm -f /etc/udev/rules.d/90-cloud-init-hook-hotplug.rules /usr/lib/udev/rules.d/90-cloud-init-hook-hotplug.rules
  udevadm control --reload
  md_mac() {
    curl -fsS -m 3 http://169.254.169.254/hetzner/v1/metadata/private-networks |
      python3 -c 'import sys, yaml; ip = sys.argv[1]; print(next(n["mac_address"] for n in yaml.safe_load(sys.stdin) or [] if n["ip"] == ip))' "$NODE_IP"
  }
  retry 60 5 md_mac >/dev/null || { log "private network $NODE_IP not in metadata"; exit 1; }
  PRIV_MAC=$(md_mac)
  retry 30 2 bash -c "grep -qil '$PRIV_MAC' /sys/class/net/*/address" || { log "no NIC with MAC $PRIV_MAC"; exit 1; }
  PRIV_IF=$(basename "$(dirname "$(grep -il "$PRIV_MAC" /sys/class/net/*/address | head -1)")")
  log "private NIC: $PRIV_IF ($PRIV_MAC) -> enp0s8"
  python3 - "$PRIV_MAC" "${ALIAS_IPS:-}" <<'PY'
import sys, yaml
mac, aliases = sys.argv[1].lower(), sys.argv[2].split()
# drop the private NIC from cloud-init's file ...
p = "/etc/netplan/50-cloud-init.yaml"
d = yaml.safe_load(open(p))
eths = d["network"].setdefault("ethernets", {})
for name in [n for n, e in eths.items() if str((e.get("match") or {}).get("macaddress", "")).lower() == mac]:
    del eths[name]
yaml.safe_dump(d, open(p, "w"), default_flow_style=False)
# ... and define it in our own file
eth = {"match": {"macaddress": mac}, "set-name": "enp0s8", "dhcp4": True}
if aliases:  # secondary IPs (Hetzner alias IPs), e.g. the Q8 egress IP
    eth["addresses"] = [a + "/32" for a in aliases]
yaml.safe_dump({"network": {"version": 2, "ethernets": {"enp0s8": eth}}}, open("/etc/netplan/60-ckne.yaml", "w"), default_flow_style=False)
PY
  chmod 600 /etc/netplan/*.yaml
  netplan generate
  if [[ "$PRIV_IF" != enp0s8 ]]; then
    ip link set "$PRIV_IF" down
    udevadm trigger --action=add --subsystem-match=net
    udevadm settle
  fi
  netplan apply
  retry 60 2 bash -c "ip -4 addr show enp0s8 | grep -q '$NODE_IP/'" || { log "enp0s8 did not get $NODE_IP"; exit 1; }
  for a in ${ALIAS_IPS:-}; do ip -4 addr show enp0s8 | grep -q "$a/" || { log "alias $a missing"; exit 1; }; done
  ip -br addr show enp0s8
  fi

  hostnamectl set-hostname "$NODE_NAME"
  sed -i '/# ckne-lab$/d' /etc/hosts
  sed -i "/\s$NODE_NAME\(\s\|$\)/d" /etc/hosts
  {
    echo "$CP_IP $CP_NAME ${HOST_ALIASES:-} # ckne-lab"
    i=0
    for w in ${WORKER_NAMES:-}; do i=$((i + 1)); echo "192.168.100.$((31 + i)) $w # ckne-lab"; done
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
# --------------------------------------------------------------------------
stage motd
if ! done_marker motd; then
  # /root/ckne: the task, the spoilers, the grader - shown on login by the MOTD
  install -d -m 0700 /root/ckne
  python3 - "$CKNE/q/question.md" <<'PY'
import sys
src = open(sys.argv[1]).read()
open("/root/ckne/TASK.md", "w").write(src.split("\n## Answer")[0].rstrip() + "\n")
open("/root/ckne/answer.md", "w").write(src)
PY
  [[ -f "$CKNE/q/solution.sh" ]] && install -m 0755 "$CKNE/q/solution.sh" /root/ckne/solution.sh
  [[ -f "$CKNE/q/verify.sh" ]] && install -m 0644 "$CKNE/q/verify.sh" /root/ckne/verify.sh
  install -m 0755 "$CKNE/common/ckne" /usr/local/bin/ckne
  for cmd in task motd check solution files; do ln -sf ckne "/usr/local/bin/$cmd"; done

  # replace Ubuntu's default login messages with the lab's
  chmod -x /etc/update-motd.d/* 2>/dev/null || true
  printf '#!/bin/sh\nCKNE_COLOR=1 COLUMNS=110 /usr/local/bin/ckne motd\n' > /etc/update-motd.d/01-ckne
  chmod 0755 /etc/update-motd.d/01-ckne
  : > /etc/motd

  # every node can ssh to the others with the lab key (e.g. terminal -> control plane)
  install -d -m 0700 /root/.ssh
  install -m 0600 /etc/ckne/id_ed25519 /root/.ssh/id_ed25519
  printf 'Host *\n  StrictHostKeyChecking accept-new\n  UserKnownHostsFile /root/.ssh/known_hosts\n' > /root/.ssh/config
  mark motd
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
  retry 5 10 apt-get install -yq containerd.io cri-tools "kubeadm=$KPKG" "kubelet=$KPKG" "kubectl=$KPKG"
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
$( ((KUBE_PROXY)) || printf 'skipPhases:\n- addon/kube-proxy\n')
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
stage pre-cilium
if ! done_marker pre-cilium; then
  retry 5 5 helm repo add cilium https://helm.cilium.io/ --force-update
  retry 5 5 helm repo update
  [[ -f "$CKNE/q/pre-cilium.sh" ]] && (cd "$CKNE/q" && bash ./pre-cilium.sh)
  mark pre-cilium
fi

# --------------------------------------------------------------------------
if [[ "$CNI" == bridge ]] && ! done_marker cni; then
  stage cni-bridge
  if [[ ! -x /opt/cni/bin/bridge ]]; then
    mkdir -p /opt/cni/bin
    retry 5 5 curl -fsSL "https://github.com/containernetworking/plugins/releases/download/$CNI_PLUGINS_VERSION/cni-plugins-linux-$ARCH-$CNI_PLUGINS_VERSION.tgz" | tar -xz -C /opt/cni/bin
  fi
  mkdir -p /etc/cni/net.d
  cat > /etc/cni/net.d/10-bridge.conflist <<'EOF'
{
  "cniVersion": "1.0.0",
  "name": "bridge",
  "plugins": [
    {
      "type": "bridge",
      "bridge": "cni0",
      "isGateway": true,
      "ipMasq": true,
      "hairpinMode": true,
      "ipam": {
        "type": "host-local",
        "ranges": [[{"subnet": "10.244.0.0/24"}]],
        "routes": [{"dst": "0.0.0.0/0"}]
      }
    },
    {"type": "portmap", "capabilities": {"portMappings": true}}
  ]
}
EOF
  mark cni
fi

# --------------------------------------------------------------------------
stage cilium
if [[ "$CNI" == cilium ]] && ! done_marker cilium; then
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
  retry 3 30 helm upgrade --install cilium cilium/cilium --version "$CILIUM_VERSION" \
    -n kube-system -f /etc/ckne/cilium-values.yaml --wait --timeout 10m
  mark cilium
fi

# --------------------------------------------------------------------------
stage cluster-ready
expected=$((1 + ${WORKERS:-0}))
if [[ "$CNI" == none ]]; then # the learner installs the CNI: just wait for every node to register
  retry 120 5 bash -c "[[ \$(kubectl get nodes --no-headers 2>/dev/null | wc -l) -ge $expected ]]"
else
  retry 120 5 bash -c "[[ \$(kubectl get nodes --no-headers 2>/dev/null | grep -cw Ready) -ge $expected ]]"
  kubectl -n kube-system rollout status deploy/coredns --timeout=10m
fi
if [[ "$CNI" == cilium ]]; then
  kubectl -n kube-system rollout status ds/cilium --timeout=10m
  retry 60 5 cilium status --wait --wait-duration 5m >/dev/null
fi

# --------------------------------------------------------------------------
stage shell
if ! done_marker shell; then
  cat > /etc/profile.d/ckne.sh <<'EOF'
[ "$(id -u)" = 0 ] || return 0   # the lab environment is root's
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
  mkdir -p /course /root/exam
  if [[ -f "$CKNE/q/setup.sh" ]]; then
    (cd "$CKNE/q" && bash ./setup.sh)
  fi
  mark question-setup
fi

mark all
echo ready > "$STATE/status"
log "lab $LAB ready"
