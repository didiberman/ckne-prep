#!/usr/bin/env bash
# Q6 - Solution: DaemonSet on the host network (node-exporter)
# Run on: ckne5291
set -e

# hostNetwork: true                    -> the Pod listens directly on the node IP:9100
# dnsPolicy: ClusterFirstWithHostNet   -> keeps cluster DNS working with hostNetwork
# tolerations: Exists                  -> also runs on tainted (control-plane) nodes
kubectl apply -f - <<'YAML'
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
      - operator: Exists
      containers:
      - name: node-exporter
        image: prom/node-exporter:v1
        ports:
        - containerPort: 9100
          hostPort: 9100
YAML
kubectl -n prometheus rollout status ds/node-exporter
kubectl -n prometheus get pods -o wide -l app=node-exporter      # Pod IP == node IP

# Step 3 - Run the query. In the exam: open http://ckne5291:30006, query
#   node_network_info{device="cilium_host"}
# and paste the result into /course/6/result.txt. Same thing via the HTTP API:
sleep 25    # give Prometheus time to scrape
curl -sG http://ckne5291:30006/api/v1/query \
  --data-urlencode 'query=node_network_info{device="cilium_host"}' > /course/6/result.txt
cat /course/6/result.txt
