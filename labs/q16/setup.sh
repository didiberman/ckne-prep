#!/usr/bin/env bash
# Q16 - NetworkPolicy for a team CoreDNS. Host ckne5291.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

COREDNS_IMAGE=$(kubectl -n kube-system get deploy coredns -o jsonpath='{.spec.template.spec.containers[0].image}')
LOIRE_DNS=10.96.53.53

dnsconf() { cat <<YAML
      dnsPolicy: None
      dnsConfig:
        nameservers: ["$LOIRE_DNS"]
        searches: ["$1.svc.cluster.local", "svc.cluster.local", "cluster.local"]
        options: [{name: ndots, value: "5"}]
YAML
}
tools() { # ns name [command]
cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: $2, namespace: $1}
spec:
  replicas: 1
  selector: {matchLabels: {app: $2}}
  template:
    metadata: {labels: {app: $2}}
    spec:
$(dnsconf "$1")
      containers:
      - name: $2
        image: $NETSHOOT_IMAGE
        command: ["sh", "-c", "${3:-sleep infinity}"]
YAML
}

{
cat <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: loire-dns}
---
apiVersion: v1
kind: Namespace
metadata: {name: loire-app}
---
apiVersion: v1
kind: Namespace
metadata: {name: loire-monitoring}
---
apiVersion: v1
kind: Namespace
metadata: {name: loire-guest}
---
apiVersion: v1
kind: ConfigMap
metadata: {name: coredns, namespace: loire-dns}
data:
  Corefile: |
    loire.internal:53 {
        errors
        log
        file /etc/coredns/db.loire.internal
        prometheus :9153
    }
    .:53 {
        errors
        health {
            lameduck 5s
        }
        ready
        prometheus :9153
        forward . 10.96.0.10
        cache 30
        loop
        reload
    }
  db.loire.internal: |
    \$ORIGIN loire.internal.
    @       3600 IN SOA ns.loire.internal. admin.loire.internal. 2026112501 7200 3600 1209600 3600
    @       3600 IN NS  ns.loire.internal.
    ns      3600 IN A   $LOIRE_DNS
    db      3600 IN A   10.20.0.15
    cache   3600 IN A   10.20.0.16
    api     3600 IN A   10.20.0.20
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: coredns, namespace: loire-dns}
spec:
  replicas: 2
  selector: {matchLabels: {app: loire-coredns}}
  template:
    metadata: {labels: {app: loire-coredns, team: loire}}
    spec:
      containers:
      - name: coredns
        image: $COREDNS_IMAGE
        args: ["-conf", "/etc/coredns/Corefile"]
        ports:
        - {containerPort: 53, name: dns, protocol: UDP}
        - {containerPort: 53, name: dns-tcp, protocol: TCP}
        - {containerPort: 9153, name: metrics, protocol: TCP}
        - {containerPort: 8080, name: health, protocol: TCP}
        readinessProbe:
          httpGet: {path: /ready, port: 8181}
          periodSeconds: 5
        livenessProbe:
          httpGet: {path: /health, port: 8080}
          periodSeconds: 10
        volumeMounts: [{name: config, mountPath: /etc/coredns}]
      volumes:
      - name: config
        configMap: {name: coredns}
---
apiVersion: v1
kind: Service
metadata: {name: coredns, namespace: loire-dns}
spec:
  clusterIP: $LOIRE_DNS
  selector: {app: loire-coredns}
  ports:
  - {name: dns, port: 53, protocol: UDP}
  - {name: dns-tcp, port: 53, protocol: TCP}
  - {name: metrics, port: 9153, protocol: TCP}
YAML
tools loire-app api
tools loire-app worker
tools loire-monitoring dns-scraper "while true; do curl -s -m 3 -o /dev/null -w 'scrape %{http_code}\\\\n' http://coredns.loire-dns:9153/metrics; sleep 10; done"
tools loire-monitoring dashboard
cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: visitor, namespace: loire-guest}
spec:
  replicas: 1
  selector: {matchLabels: {app: visitor}}
  template:
    metadata: {labels: {app: visitor}}
    spec:
      containers:
      - {name: visitor, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
YAML
} | kapply
for ns in loire-dns loire-app loire-monitoring loire-guest; do pods_ready "$ns"; done
retry 20 3 kubectl -n loire-app exec deploy/api -- nslookup db.loire.internal >/dev/null
