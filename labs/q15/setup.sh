#!/usr/bin/env bash
# Q15 - Cilium BGP Control Plane. Host ckne5291 with FRR router container (podman).
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

mkdir -p /course/15
cp files/cluster-config.yaml files/peer-config.yaml files/advertisement.yaml /course/15/

# --- the "data center router": FRR in podman, network 10.10.0.0/24, node = 10.10.0.1
retry 5 10 apt-get install -yq podman netavark aardvark-dns
# Force podman's own network stack: with the CNI backend, "routernet" would be written to
# /etc/cni/net.d - and Cilium (the cluster CNI) removes foreign configs from there.
mkdir -p /etc/containers/containers.conf.d
printf '[network]\nnetwork_backend = "netavark"\n' > /etc/containers/containers.conf.d/ckne.conf
[[ $(podman info --format '{{.Host.NetworkBackend}}') == netavark ]] || podman system reset -f
mkdir -p /etc/ckne-router
install -m 0644 files/frr.conf /etc/ckne-router/frr.conf
install -m 0644 files/daemons /etc/ckne-router/daemons
touch /etc/ckne-router/vtysh.conf
podman network exists routernet || podman network create --subnet 10.10.0.0/24 --gateway 10.10.0.1 routernet
retry 5 10 podman pull "$FRR_IMAGE"
podman rm -f router >/dev/null 2>&1 || true
podman run -d --name router --restart always --network routernet --ip 10.10.0.2 \
  --cap-add NET_ADMIN --cap-add NET_RAW --cap-add SYS_ADMIN \
  -v /etc/ckne-router:/etc/frr:Z "$FRR_IMAGE"
retry 30 3 podman exec router vtysh -c "show bgp summary" >/dev/null
sha256sum /etc/ckne-router/frr.conf | awk '{print $1}' > /var/lib/ckne/q15-frr.sha
podman inspect router --format '{{.Id}}' > /var/lib/ckne/q15-router.id

# --- LoadBalancer Services with IPs from Cilium LB-IPAM
lb_pool tiber-pool 172.20.10.10 172.20.10.50
kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: tiber}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: web, namespace: tiber}
spec:
  replicas: 1
  selector: {matchLabels: {app: web}}
  template:
    metadata: {labels: {app: web}}
    spec:
      containers:
      - {name: web, image: $WHOAMI_IMAGE, ports: [{containerPort: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: frontend, namespace: tiber, labels: {exposure: external}}
spec: {type: LoadBalancer, selector: {app: web}, ports: [{port: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: api, namespace: tiber, labels: {exposure: external}}
spec: {type: LoadBalancer, selector: {app: web}, ports: [{port: 8080, targetPort: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: backoffice, namespace: tiber, labels: {exposure: internal}}
spec: {type: LoadBalancer, selector: {app: web}, ports: [{port: 80}]}
---
apiVersion: v1
kind: Service
metadata: {name: metrics, namespace: tiber}
spec: {type: LoadBalancer, selector: {app: web}, ports: [{port: 9100, targetPort: 80}]}
YAML
rollout tiber deploy/web
retry 30 5 bash -c '[[ $(kubectl -n tiber get svc -o json | jq "[.items[] | select(.status.loadBalancer.ingress[0].ip != null)] | length") == 4 ]]'
