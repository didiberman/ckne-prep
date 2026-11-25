# Question 6 – DaemonSet on the host network (node-exporter)

- **Host:** `ssh ckne5291`
- **Topics:** DaemonSet · DNS for Services and Pods

## Scenario (as given)

Prometheus is installed in *Namespace* `prometheus` and can be accessed at `http://ckne5291:30006`. It is configured to scrape node metrics from port `9100` on the node's host IP, but nothing is listening there yet:

1. Create a new *DaemonSet* `node-exporter` using image `prom/node-exporter:v1`. The *Pods* should be reachable on port `9100` directly on every node's host IP, without creating any additional *Service*
2. Cluster DNS should still work from inside the *DaemonSet* *Pods*
3. Run Prometheus query `node_network_info{...}` filtered by device `cilium_host` and write the query output into `/course/6/result.txt`

> ℹ️ To extract information from the Prometheus UI, simply highlight the text in Firefox, copy it, and paste it into the file

## Answer

**Idea:** `hostNetwork: true` makes the Pod listen on the node IP. With `hostNetwork`, the default DNS policy is the *node's* resolver, so cluster DNS breaks – fix with `dnsPolicy: ClusterFirstWithHostNet`.

```yaml
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: node-exporter
  namespace: prometheus
spec:
  selector:
    matchLabels:
      app: node-exporter
  template:
    metadata:
      labels:
        app: node-exporter
    spec:
      hostNetwork: true
      dnsPolicy: ClusterFirstWithHostNet
      tolerations:
      - operator: Exists          # also run on the control-plane node
      containers:
      - name: node-exporter
        image: prom/node-exporter:v1
        ports:
        - containerPort: 9100
          hostPort: 9100
```

```bash
kubectl apply -f node-exporter.yaml
kubectl -n prometheus get ds node-exporter       # DESIRED == READY (every node)
```

### Query

In the Prometheus UI (`http://ckne5291:30006`), run:

```
node_network_info{device="cilium_host"}
```

Copy the output from the table view into the file:

```bash
vi /course/6/result.txt
```

(CLI alternative: `curl -sG http://ckne5291:30006/api/v1/query --data-urlencode 'query=node_network_info{device="cilium_host"}' > /course/6/result.txt`)

## Verify

```bash
kubectl -n prometheus get pods -o wide -l app=node-exporter       # one per node, IPs == node IPs
curl -s http://<NODE_IP>:9100/metrics | head
kubectl -n prometheus exec ds/node-exporter -- nslookup kubernetes.default   # only if the image has nslookup
```

Prometheus UI → Status → Targets: node targets `UP`.

## Gotchas

- `dnsPolicy: ClusterFirstWithHostNet` is the "DNS should still work" part.
- Tolerate control-plane taints, otherwise that node has no exporter.
- No `Service` allowed/needed – Prometheus scrapes the host IP directly.
