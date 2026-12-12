#!/usr/bin/env bash
# Isovalent task A-03 - HTTPRoute header-based canary (Envoy Gateway). Host ckne-taska-03.
set -Eeuo pipefail
source /opt/ckne/common/lib.sh
source /opt/ckne/common/versions.env

install_envoy_gateway   # the chart brings the Gateway API CRDs
lb_pool gateway-pool 192.168.100.240 192.168.100.250
mkdir -p /root/exam/task3

version() { # v1|v2
  cat <<YAML
---
apiVersion: apps/v1
kind: Deployment
metadata: {name: shop-$1, namespace: shop}
spec:
  replicas: 1
  selector: {matchLabels: {app: shop, version: $1}}
  template:
    metadata: {labels: {app: shop, version: $1}}
    spec:
      containers:
      - name: shop
        image: $HTTP_ECHO_IMAGE
        args: ["-listen=:8080", "-text=$1"]
        ports: [{name: http, containerPort: 8080}]
---
apiVersion: v1
kind: Service
metadata: {name: shop-$1, namespace: shop}
spec:
  selector: {app: shop, version: $1}
  ports: [{name: http, port: 8080, targetPort: http}]
YAML
}
{
  cat <<YAML
apiVersion: gateway.networking.k8s.io/v1
kind: GatewayClass
metadata: {name: eg}
spec:
  controllerName: gateway.envoyproxy.io/gatewayclass-controller
---
apiVersion: v1
kind: Namespace
metadata: {name: shop}
---
apiVersion: gateway.networking.k8s.io/v1
kind: Gateway
metadata: {name: shop-gateway, namespace: shop}
spec:
  gatewayClassName: eg
  listeners:
  - name: http
    protocol: HTTP
    port: 80
    hostname: shop.example.com
YAML
  version v1
  version v2
} | kapply
rollout shop deploy/shop-v1
rollout shop deploy/shop-v2
retry 60 5 bash -c '[[ $(kubectl -n shop get gateway shop-gateway -o jsonpath="{.status.conditions[?(@.type==\"Programmed\")].status}") == True ]]'
retry 30 5 bash -c '[[ -n $(kubectl -n shop get gateway shop-gateway -o jsonpath="{.status.addresses[0].value}") ]]'
