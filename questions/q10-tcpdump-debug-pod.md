# Question 10 – tcpdump a Pod and find the receiver

- **Host:** `ssh ckne9348`
- **Topics:** tcpdump Man Page · Debug Running Pods

> The screenshot of this question did not show the question number; the task path `/course/10/` identifies it as Q10.

## Scenario (as given)

There are various resources running in *Namespace* `volga`.

1. There is a *Pod* `inspect-me`. Use `tcpdump` to capture all traffic to and from this *Pod* for ~10 seconds and write the capture to `/course/10/capture.pcap`
2. There are *Deployments* `sender`, `receiver-1`, `receiver-2`, and `receiver-3`. The `sender` transmits code `b93fea46` to one of the receivers. Find which receiver *Deployment* receives the code and scale it down to 0 replicas

## Answer

### 1. Capture inside the Pod's network namespace

Attach an ephemeral debug container (shares the Pod's network namespace) with a tcpdump-capable image:

```bash
kubectl -n volga debug -it inspect-me --image=nicolaka/netshoot --profile=netadmin -c debugger -- sh
# inside the debug container:
timeout 10 tcpdump -i any -w /tmp/capture.pcap
exit
```

Copy the file to the host:

```bash
kubectl -n volga cp -c debugger inspect-me:/tmp/capture.pcap /course/10/capture.pcap
ls -l /course/10/capture.pcap
```

*Alternative (on the node, if the image can't be pulled):* find the Pod's veth/netns and run `sudo tcpdump -i <lxc…/veth…> -w /course/10/capture.pcap` for ~10 s (`timeout 10 …`).

### 2. Find the receiver that gets `b93fea46`

Look at what the sender does, then sniff for the code:

```bash
kubectl -n volga logs deploy/sender | tail
kubectl -n volga get pods -o wide                    # map pod IPs -> receivers
```

Sniff for the string in the traffic (on the sender, or on each receiver):

```bash
kubectl -n volga debug -it deploy/sender --image=nicolaka/netshoot --profile=netadmin -- \
  tcpdump -i any -A -nn | grep -B10 b93fea46
# or, when reading the earlier capture:
tcpdump -nn -A -r /course/10/capture.pcap | grep -B10 b93fea46
```

The destination IP/port next to the match → matching Pod/Service → that receiver. Alternatively debug each `receiver-N` and see which one shows the string.

Scale it down:

```bash
kubectl -n volga scale deploy receiver-<N> --replicas=0
```

## Verify

```bash
tcpdump -nn -r /course/10/capture.pcap | head      # packets present
kubectl -n volga get deploy                         # receiver-<N> 0/0
```

## Gotchas

- Ephemeral containers can't be removed; pick a clear name (`-c debugger`).
- `tcpdump -i any` captures both directions of the Pod's traffic.
- Don't scale the wrong receiver – confirm the code string in a packet first.
- *(The exact traffic path in this lab isn't visible from the question; the approach above is the general method.)*
