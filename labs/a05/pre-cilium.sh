#!/usr/bin/env bash
# A-05: the "external" network 172.18.250.0/24, before Cilium starts (Cilium attaches to net0).
#   net0 (this node)  172.18.250.2/24 primary + 172.18.250.42/24 (the approved source IP)
#   invoicing API     172.18.250.10:8000 in network namespace "api"
# Both are macvlans in bridge mode on a dummy parent, so they can talk to each other.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh

install -D -m 0755 files/invoicing-api.py /opt/ckne-api/invoicing-api.py
cat > /usr/local/sbin/ckne-extnet <<'SH'
#!/bin/sh
set -e
ip link show extnet >/dev/null 2>&1 || ip link add extnet type dummy
ip link set extnet up
if ! ip link show net0 >/dev/null 2>&1; then
  ip link add net0 link extnet type macvlan mode bridge
  ip addr add 172.18.250.2/24 dev net0
  ip addr add 172.18.250.42/24 dev net0
fi
ip link set net0 up
ip netns list | grep -qw api || ip netns add api
if ! ip netns exec api ip link show api0 >/dev/null 2>&1; then
  ip link add api0 link extnet type macvlan mode bridge
  ip link set api0 netns api
  ip netns exec api ip addr add 172.18.250.10/24 dev api0
fi
ip netns exec api ip link set lo up
ip netns exec api ip link set api0 up
ip netns exec api ip route replace default via 172.18.250.2
SH
chmod 0755 /usr/local/sbin/ckne-extnet
cat > /etc/systemd/system/ckne-invoicing-api.service <<'UNIT'
[Unit]
Description=CKNE lab A-05: external invoicing API on 172.18.250.10:8000
After=network-online.target
[Service]
ExecStartPre=/usr/local/sbin/ckne-extnet
ExecStart=/usr/sbin/ip netns exec api /usr/bin/python3 /opt/ckne-api/invoicing-api.py
Restart=always
[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable --now ckne-invoicing-api.service
retry 10 2 bash -c 'curl -s -m 2 --interface 172.18.250.42 http://172.18.250.10:8000 | grep -q "Access granted"'
curl -s -m 2 --interface 172.18.250.2 http://172.18.250.10:8000 | grep -q "Access denied"
ip -br addr show net0
