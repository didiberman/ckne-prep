#!/usr/bin/env bash
# Q2 - NetworkPolicies in a locked-down Namespace. Host ckne8532.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

kapply <<YAML
apiVersion: v1
kind: Namespace
metadata: {name: congo-payments}
---
apiVersion: v1
kind: Namespace
metadata: {name: congo-checkout}
---
apiVersion: v1
kind: Namespace
metadata: {name: congo-analytics}
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
  namespace: congo-payments
spec:
  podSelector: {}
  policyTypes: [Ingress, Egress]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: payments, namespace: congo-payments}
spec:
  replicas: 1
  selector: {matchLabels: {app: payments}}
  template:
    metadata:
      labels: {app: payments}
      annotations: {kubectl.kubernetes.io/default-container: payments}
    spec:
      containers:
      - name: payments
        image: $NETSHOOT_IMAGE
        command: ["sleep", "infinity"]
      - name: api
        image: $WHOAMI_IMAGE
        args: ["--port", "8080"]
        ports: [{containerPort: 8080, name: api}]
      - name: metrics
        image: $WHOAMI_IMAGE
        args: ["--port", "9090"]
        ports: [{containerPort: 9090, name: metrics}]
---
apiVersion: v1
kind: Service
metadata: {name: payments, namespace: congo-payments}
spec:
  selector: {app: payments}
  ports:
  - {name: api, port: 8080, targetPort: 8080}
  - {name: metrics, port: 9090, targetPort: 9090}
---
apiVersion: apps/v1
kind: StatefulSet
metadata: {name: database, namespace: congo-payments}
spec:
  serviceName: database
  replicas: 1
  selector: {matchLabels: {app: database}}
  template:
    metadata: {labels: {app: database}}
    spec:
      containers:
      - name: database
        image: $WHOAMI_IMAGE
        args: ["--port", "5432"]
        ports: [{containerPort: 5432, name: postgres}]
---
apiVersion: v1
kind: Service
metadata: {name: database, namespace: congo-payments}
spec:
  selector: {app: database}
  ports: [{name: postgres, port: 5432, targetPort: 5432}]
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: checkout, namespace: congo-checkout}
spec:
  replicas: 1
  selector: {matchLabels: {app: checkout}}
  template:
    metadata: {labels: {app: checkout}}
    spec:
      containers:
      - {name: checkout, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: cart, namespace: congo-checkout}
spec:
  replicas: 1
  selector: {matchLabels: {app: cart}}
  template:
    metadata: {labels: {app: cart}}
    spec:
      containers:
      - {name: cart, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: analytics, namespace: congo-analytics}
spec:
  replicas: 1
  selector: {matchLabels: {app: analytics}}
  template:
    metadata: {labels: {app: analytics}}
    spec:
      containers:
      - {name: analytics, image: $NETSHOOT_IMAGE, command: ["sleep", "infinity"]}
YAML
for ns in congo-payments congo-checkout congo-analytics; do pods_ready "$ns"; done
baseline q02-deny networkpolicy default-deny-all -n congo-payments
baseline q02-other-ns-netpol networkpolicy -n congo-checkout
baseline q02-other-ns-netpol2 networkpolicy -n congo-analytics
baseline q02-workloads deploy,sts,svc -n congo-payments
