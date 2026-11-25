#!/usr/bin/env bash
# Q15 - Solution: Cilium BGP Control Plane
# Run on: ckne5291
set -e
cd /course/15

# The three templates, filled in. The names must chain together:
#   ClusterConfig peerConfigRef.name      -> PeerConfig name      (bgp-peer)
#   PeerConfig advertisements.matchLabels -> Advertisement labels (advertise: bgp)

# Who peers with whom: our node (ASN 65001) <-> router 10.10.0.2 (ASN 65000)
cat > cluster-config.yaml <<'YAML'
apiVersion: cilium.io/v2
kind: CiliumBGPClusterConfig
metadata:
  name: bgp-cluster
spec:
  nodeSelector:
    matchLabels:
      kubernetes.io/hostname: ckne5291
  bgpInstances:
  - name: instance-65001
    localASN: 65001
    peers:
    - name: router
      peerAddress: 10.10.0.2
      peerASN: 65000
      peerConfigRef:
        name: bgp-peer
YAML

# Which advertisements are sent to the peer
cat > peer-config.yaml <<'YAML'
apiVersion: cilium.io/v2
kind: CiliumBGPPeerConfig
metadata:
  name: bgp-peer
spec:
  families:
  - afi: ipv4
    safi: unicast
    advertisements:
      matchLabels:
        advertise: bgp
YAML

# What is announced: LoadBalancer IPs of Services labelled exposure=external only
cat > advertisement.yaml <<'YAML'
apiVersion: cilium.io/v2
kind: CiliumBGPAdvertisement
metadata:
  name: lb-services
  labels:
    advertise: bgp
spec:
  advertisements:
  - advertisementType: Service
    service:
      addresses:
      - LoadBalancerIP
    selector:
      matchLabels:
        exposure: external
YAML

kubectl apply -f cluster-config.yaml -f peer-config.yaml -f advertisement.yaml

# Check on the cluster and on the router
sleep 30
cilium bgp peers                                   # Session State: established
cilium bgp routes advertised ipv4 unicast          # only the exposure=external IPs
podman exec router vtysh -c "show ip bgp"
kubectl -n tiber get svc --show-labels
