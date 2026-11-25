# Q10 verification (runs on ckne9348)
PCAP=/course/10/capture.pcap
ANSWER=$(cat /var/lib/ckne/q10-answer)
PODIP=$(kubectl -n volga get pod inspect-me -o jsonpath='{.status.podIP}')

pcap_valid() { tcpdump -nn -r "$PCAP" -c 1 >/dev/null 2>&1; }
both_directions() {
  local src dst
  src=$(tcpdump -nn -r "$PCAP" "src host $PODIP" 2>/dev/null | wc -l)
  dst=$(tcpdump -nn -r "$PCAP" "dst host $PODIP" 2>/dev/null | wc -l)
  echo "packets from inspect-me ($PODIP): $src, to it: $dst"
  ((src > 0 && dst > 0))
}
only_pod_traffic() {
  local all pod
  all=$(tcpdump -nn -r "$PCAP" ip 2>/dev/null | wc -l)
  pod=$(tcpdump -nn -r "$PCAP" "ip and host $PODIP" 2>/dev/null | wc -l)
  echo "IP packets: $all, involving inspect-me: $pod"
  ((all > 0 && pod == all))
}
duration() {
  local d
  d=$(tcpdump -tt -nn -r "$PCAP" 2>/dev/null | awk 'NR==1{f=$1} {l=$1} END{printf "%d", l-f}')
  echo "capture spans ${d}s"
  ((d >= 6 && d <= 60))
}
replicas() { kubectl -n volga get deploy "$1" -o jsonpath='{.spec.replicas}'; }
right_scaled() { local r; r=$(replicas "$ANSWER"); echo "$ANSWER replicas=$r"; [[ $r == 0 ]]; }
others_untouched() {
  local d
  for d in receiver-1 receiver-2 receiver-3 sender; do
    [[ $d == "$ANSWER" ]] && continue
    [[ $(replicas "$d") == 1 ]] || { echo "$d replicas=$(replicas "$d") (should stay 1)"; return 1; }
  done
}

section "1. Capture of Pod inspect-me"
check "$PCAP exists and is a valid pcap" pcap_valid
check "contains traffic to and from inspect-me" both_directions
check "contains only inspect-me's traffic" only_pod_traffic
check "covers roughly 10 seconds" duration
section "2. Receiver of code b93fea46"
check "the receiver that gets b93fea46 is scaled to 0" right_scaled
check "the other receivers and the sender were not scaled" others_untouched
summary
