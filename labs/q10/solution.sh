#!/usr/bin/env bash
# Q10 - Solution: tcpdump a Pod and find the receiver
# Run on: ckne9348
set -e

# Part 1 - Capture inside the Pod's network namespace with an ephemeral debug
#          container (it shares the Pod's network). In the exam you'd use -it and
#          run tcpdump by hand; here it runs non-interactively and stays alive so
#          we can copy the file out.
kubectl -n volga debug inspect-me --image=nicolaka/netshoot:v0.17 --profile=netadmin -c debugger -- \
  sh -c 'timeout 10 tcpdump -i any -w /tmp/capture.pcap; sleep 3600'
sleep 16
kubectl -n volga cp -c debugger inspect-me:/tmp/capture.pcap /course/10/capture.pcap
tcpdump -nn -r /course/10/capture.pcap | head -5

# Part 2 - Who receives code b93fea46?
#   Watch the sender's HTTP traffic and print the packet that contains the code.
#   The destination IP in that packet is the receiver Pod.
kubectl -n volga get pods -o wide
SENDER_IP=$(kubectl -n volga get pod -l app=sender -o jsonpath='{.items[0].status.podIP}')
timeout 30 tcpdump -i any -nn -A -l "src host $SENDER_IP and tcp dst port 80" 2>/dev/null \
  | grep -m1 -B20 b93fea46 | grep ' > ' | tail -1 | tee /tmp/q10-packet.txt
#   e.g.  "IP 10.244.0.12.51234 > 10.244.0.57.80: ..."  -> receiver IP is 10.244.0.57
RECEIVER_IP=$(grep -oE '> [0-9.]+\.80:' /tmp/q10-packet.txt | grep -oE '[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+')
echo "receiver Pod IP: $RECEIVER_IP"
kubectl -n volga get pods -o wide | grep "$RECEIVER_IP"

# Scale that receiver's Deployment to 0
RECEIVER=$(kubectl -n volga get pods -o wide | grep -w "$RECEIVER_IP" | awk '{print $1}' | sed 's/-[a-z0-9]*-[a-z0-9]*$//')
kubectl -n volga scale deploy "$RECEIVER" --replicas=0
kubectl -n volga get deploy
