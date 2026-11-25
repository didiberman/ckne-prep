# Question 20 – Service without selector + manual EndpointSlice

- **Host:** `ssh ckne5291`
- **Topics:** Service · EndpointSlices

## Scenario (as given)

There are three *Namespaces*:

- `tigris-east-lb` contains a *Deployment* `monitor` which tries to reach `inspector.tigris-east-a:80`, but is failing.
- `tigris-east-a` is broken and the *Deployment* that should be running there is gone.
- `tigris-east-b` contains a working *Deployment* `inspector` with *Service* `inspector`.

Let's assume you're not able to change anything in `tigris-east-lb` and *Pods* cannot be created in `tigris-east-a`.

As a temporary fast fix so that `monitor` reaches `inspector.tigris-east-a:80` again:

1. Create a *Service* `inspector` in `tigris-east-a` without selector
2. Create a matching *EndpointSlice* which points to all *Pods* of *Deployment* `inspector` in `tigris-east-b`

Do not alter any existing resources.

## Answer

**Idea:** A Service without selector gets no endpoints automatically. An `EndpointSlice` labelled `kubernetes.io/service-name: <service>` in the same namespace supplies them manually – here the Pod IPs from another namespace.

### 1. Collect the info

```bash
kubectl -n tigris-east-b get pods -o wide -l <inspector-selector>     # all Pod IPs of the inspector Deployment
kubectl -n tigris-east-b get svc inspector -o yaml                    # targetPort = the port the pods listen on
kubectl -n tigris-east-b get deploy inspector -o jsonpath='{.spec.selector.matchLabels}'
```

### 2. Service (no selector) + EndpointSlice

```yaml
apiVersion: v1
kind: Service
metadata:
  name: inspector
  namespace: tigris-east-a
spec:
  ports:
  - port: 80
    targetPort: 80          # pod port from step 1
    protocol: TCP
---
apiVersion: discovery.k8s.io/v1
kind: EndpointSlice
metadata:
  name: inspector
  namespace: tigris-east-a
  labels:
    kubernetes.io/service-name: inspector     # <- links the slice to the Service
addressType: IPv4
ports:
- port: 80                  # port on the Pods (must match what they listen on)
  protocol: TCP
endpoints:
- addresses: ["<POD_IP_1>"]
- addresses: ["<POD_IP_2>"]
# one entry per Pod of Deployment inspector in tigris-east-b
```

```bash
kubectl apply -f inspector-a.yaml
```

## Verify

```bash
kubectl -n tigris-east-a get svc,endpointslice
kubectl -n tigris-east-lb exec deploy/monitor -- curl -s -m 3 inspector.tigris-east-a:80     # reads only; no changes
```

## Gotchas

- The `kubernetes.io/service-name` label is mandatory – without it the slice is not attached.
- The EndpointSlice `port` is the **Pod's** port, not the Service port.
- Include **all** inspector Pods; Pod IPs change if Pods restart – hence "temporary fast fix".
- Don't touch `tigris-east-lb` or the existing resources in `tigris-east-b`.
