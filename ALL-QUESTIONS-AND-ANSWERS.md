# CKNE Simulator – All Questions & Answers

All 20 questions first (Part 1), all answers at the bottom (Part 2). Per-question files are in [`questions/`](./questions); see [README.md](./README.md) for notes and caveats (answers are not tested against the real simulator clusters).

| # | Topic | | |
|---|---|---|---|
| 1 | Per-Service load balancing algorithm (Maglev) | [question](#q1) | [answer](#a1) |
| 2 | Additional NetworkPolicies in a locked-down Namespace | [question](#q2) | [answer](#a2) |
| 3 | Istio ambient mesh, waypoint and AuthorizationPolicy | [question](#q3) | [answer](#a3) |
| 4 | Fix targetPort, scale, LoadBalancer without NodePort (MetalLB) | [question](#q4) | [answer](#a4) |
| 5 | WireGuard transparent encryption | [question](#q5) | [answer](#a5) |
| 6 | DaemonSet on the host network (node-exporter) | [question](#q6) | [answer](#a6) |
| 7 | Gateway API: GRPCRoute | [question](#q7) | [answer](#a7) |
| 8 | Cilium Egress Gateway | [question](#q8) | [answer](#a8) |
| 9 | Cilium Layer 7 egress policy | [question](#q9) | [answer](#a9) |
| 10 | tcpdump a Pod and find the receiver | [question](#q10) | [answer](#a10) |
| 11 | Native sidecar with conntrack and capabilities | [question](#q11) | [answer](#a11) |
| 12 | Gateway API Inference Extension | [question](#q12) | [answer](#a12) |
| 13 | externalTrafficPolicy and session affinity | [question](#q13) | [answer](#a13) |
| 14 | Policy audit mode, deny policies, Hubble AUDIT flows | [question](#q14) | [answer](#a14) |
| 15 | Cilium BGP Control Plane | [question](#q15) | [answer](#a15) |
| 16 | NetworkPolicy for a team CoreDNS | [question](#q16) | [answer](#a16) |
| 17 | initContainer with nftables NAT redirect | [question](#q17) | [answer](#a17) |
| 18 | Gateway API: HTTPS termination and HTTP→HTTPS redirect | [question](#q18) | [answer](#a18) |
| 19 | CoreDNS: query logging and rewrite | [question](#q19) | [answer](#a19) |
| 20 | Service without selector + manual EndpointSlice | [question](#q20) | [answer](#a20) |

---

## Part 1 – Questions

<a id="q1"></a>
### Question 1 – Per-Service load balancing algorithm (Maglev)


- **Host:** `ssh ckne1074`
- **Topics:** Kubernetes Without kube-proxy · Cilium Helm Reference


The cluster uses Cilium as its CNI with BPF-based kube-proxy replacement enabled. There is a *Deployment* `backend` with a NodePort *Service* `backend-svc` in *Namespace* `rhine`.

Cilium was installed using Helm values, the currently used ones are available at `/course/1/values.yaml`.

1. Enable the Cilium per-*Service* load balancing algorithm annotation feature
   - Add the changes to `/course/1/values.yaml`
   - Apply the file to the existing Cilium installation
2. Configure *Service* `backend-svc` to use the `maglev` (consistent hashing) load balancing algorithm

Ensure the Cilium agents are running with the new configuration and the *Service* is using `maglev`.

> ℹ️ The Helm values can be applied using `cilium upgrade` or `helm upgrade`
>
> ℹ️ BPF state can be inspected inside the Cilium agent *Pod* with `cilium-dbg service list` and `cilium-dbg bpf lb maglev list`

➡️ [Jump to the answer of Question 1](#a1)

---

<a id="q2"></a>
### Question 2 – Additional NetworkPolicies in a locked-down Namespace


- **Host:** `ssh ckne8532`
- **Topics:** Network Policies · Declare Network Policy


*Namespace* `congo-payments` is completely locked down by an existing *NetworkPolicy* which should not be changed.

Create one or multiple additional policies (native or Cilium) in *Namespace* `congo-payments`:

1. *Deployment* `payments` can resolve DNS using the cluster-internal CoreDNS
2. *Deployment* `payments` can reach *StatefulSet* `database` on TCP port `5432`
3. *Deployment* `checkout` in *Namespace* `congo-checkout` can reach *Deployment* `payments` on TCP port `8080`
4. *Deployment* `analytics` in *Namespace* `congo-analytics` can reach *Deployment* `payments` on TCP port `9090`

These connections should work afterwards and can be tested like this:

```bash
k -n congo-payments exec deploy/payments -- nslookup kubernetes.default.svc.cluster.local
k -n congo-payments exec deploy/payments -- curl -s -m 3 database.congo-payments:5432
k -n congo-checkout exec deploy/checkout -- curl -s -m 3 payments.congo-payments:8080
k -n congo-analytics exec deploy/analytics -- curl -s -m 3 payments.congo-payments:9090
```

> ℹ️ Only create policies in *Namespace* `congo-payments`, the other *Namespaces* should not be changed

➡️ [Jump to the answer of Question 2](#a2)

---

<a id="q3"></a>
### Question 3 – Istio ambient mesh, waypoint and AuthorizationPolicy


- **Host:** `ssh ckne9348`
- **Topics:** Configure waypoint proxies · Authorization Policy

> The screenshot of this question did not show the question number; it sits between Q2 and Q4, so it is Q3.


Istio is installed in ambient mode. In *Namespace* `seine` the *Deployment* `ledger` provides an API on port `8080`, which is called by *Deployments* `billing` and `analytics`. Each of them runs with its own *ServiceAccount*. A waypoint `waypoint` already exists in the *Namespace* but isn't used yet:

1. Add *Namespace* `seine` to the ambient mesh
2. Traffic to *Service* `ledger` should go through the waypoint
3. Create *AuthorizationPolicy* `ledger` which allows:
   - *ServiceAccount* `billing` to use any method on paths starting with `/payments/`
   - *ServiceAccount* `analytics` to only use method `GET`

   Every other request to `ledger` should be denied

These commands can be used to test the connections:

```bash
k -n seine exec deploy/billing -- curl -s -m 3 -X POST ledger:8080/payments/7
k -n seine exec deploy/billing -- curl -s -m 3 -X DELETE ledger:8080/admin
k -n seine exec deploy/analytics -- curl -s -m 3 ledger:8080/reports
k -n seine exec deploy/analytics -- curl -s -m 3 -X POST ledger:8080/reports
```

➡️ [Jump to the answer of Question 3](#a3)

---

<a id="q4"></a>
### Question 4 – Fix targetPort, scale, LoadBalancer without NodePort (MetalLB)


- **Host:** `ssh ckne2705`
- **Topics:** Service · MetalLB Usage


For app `req-multiple` in *Namespace* `thames`:

1. Fix the `targetPort` of *Service* `req-multiple` so it correctly forwards traffic to the *Pods*
2. Scale the *Deployment* up to 3 replicas
3. Convert *Service* `req-multiple` to type `LoadBalancer` and ensure the *Service* does not get any NodePort assigned
4. *Service* should be reachable via LoadBalancer IP

> ℹ️ MetalLB is installed to assign IP addresses to LoadBalancer *Services*

➡️ [Jump to the answer of Question 4](#a4)

---

<a id="q5"></a>
### Question 5 – WireGuard transparent encryption


- **Host:** `ssh ckne8532`
- **Topics:** WireGuard Transparent Encryption · Cilium Helm Reference


In *Namespace* `douro` the *Deployment* `client` runs on node `ckne8532-node1` and sends payment data every few seconds to *Deployment* `server`, which runs on node `ckne8532`. Traffic should be encrypted using WireGuard:

1. Enable Cilium transparent encryption using WireGuard. Use `cilium upgrade` or `helm upgrade` and keep all existing values
2. Use `tcpdump` to capture at least 10 packets of the **encrypted** WireGuard traffic between the two nodes on node `ckne8532` and store them in `/course/5/encrypted.pcap`

> ℹ️ The worker can be reached with `ssh ckne8532-node1` from `ckne8532`, but it shouldn't be needed for this question
>
> ℹ️ The encryption status of a node can be checked with `cilium-dbg encrypt status` inside the Cilium agent *Pod* running on that node

➡️ [Jump to the answer of Question 5](#a5)

---

<a id="q6"></a>
### Question 6 – DaemonSet on the host network (node-exporter)


- **Host:** `ssh ckne5291`
- **Topics:** DaemonSet · DNS for Services and Pods


Prometheus is installed in *Namespace* `prometheus` and can be accessed at `http://ckne5291:30006`. It is configured to scrape node metrics from port `9100` on the node's host IP, but nothing is listening there yet:

1. Create a new *DaemonSet* `node-exporter` using image `prom/node-exporter:v1`. The *Pods* should be reachable on port `9100` directly on every node's host IP, without creating any additional *Service*
2. Cluster DNS should still work from inside the *DaemonSet* *Pods*
3. Run Prometheus query `node_network_info{...}` filtered by device `cilium_host` and write the query output into `/course/6/result.txt`

> ℹ️ To extract information from the Prometheus UI, simply highlight the text in Firefox, copy it, and paste it into the file

➡️ [Jump to the answer of Question 6](#a6)

---

<a id="q7"></a>
### Question 7 – Gateway API: GRPCRoute


- **Host:** `ssh ckne4619`
- **Topics:** Gateway API · gRPC Routing


Gateway API *Gateway* `eg` exists in *Namespace* `envoy-gateway`. Its backing *Service* is a LoadBalancer in *Namespace* `envoy-gateway-system`.

A gRPC echo backend *Deployment* `grpc-echo` with *Service* `grpc-echo-svc` runs in *Namespace* `mekong`.

1. Configure the *Gateway*'s HTTP listener `allowedRoutes` to only allow `GRPCRoute` kinds
2. Create a *GRPCRoute* in *Namespace* `mekong` that routes traffic to *Service* `grpc-echo-svc` on port `9000`

You can use `grpcurl` to test the connection via the *Service*'s NodePort:

```bash
grpcurl -plaintext ckne4619:<NodePort> yages.Echo.Ping
```

➡️ [Jump to the answer of Question 7](#a7)

---

<a id="q8"></a>
### Question 8 – Cilium Egress Gateway


- **Host:** `ssh ckne2705`
- **Topics:** Cilium Egress Gateway · Cilium Configuration


A *Deployment* `exiter` is running in *Namespace* `snake`. All outbound cluster-external traffic from those *Pods* should leave the cluster with source IP `192.168.100.155` (a secondary IP that is already present on the node's `enp0s8`), routed by a Cilium egress gateway.

1. Enable the egress gateway feature in Cilium by editing *ConfigMap* `cilium-config`, ensure the change takes effect
2. Create a *CiliumEgressGatewayPolicy* named `snake-egress` that:
   - selects *Pods* with label `app=exiter` in *Namespace* `snake`
   - excludes the cluster's Pod CIDR (`10.244.0.0/16`) and Service CIDR (`10.96.0.0/12`)
   - uses the master node as gateway with `egressIP: 192.168.100.155`

> ℹ️ The Pod and Service CIDRs must be excluded, otherwise in-cluster traffic would be SNAT'd through the egress path and break

Verify by inspecting Cilium's egress-gateway BPF map on the node with `cilium-dbg bpf egress list` inside the Cilium agent *Pod*.

> ℹ️ There is a *CiliumEgressGatewayPolicy* template with placeholders at `/course/8/egress-policy.yaml`

➡️ [Jump to the answer of Question 8](#a8)

---

<a id="q9"></a>
### Question 9 – Cilium Layer 7 egress policy


- **Host:** `ssh ckne1074`
- **Topics:** Layer 7 Policies · Hubble CLI

> The screenshot of this question did not show the question number; it sits between Q8 and Q10, so it is Q9.


In *Namespace* `tagus` the *Deployment* `inventory` provides an API on port `8080`. Other *Deployments* like `reporter` and `auditor` call it. The `reporter` should only be able to read stock data. Restrict its outgoing traffic using a *CiliumNetworkPolicy*:

1. It can only call `inventory` using method `GET` on paths starting with `/stock/`, every other request to `inventory` is denied
2. DNS resolution only via the cluster-internal CoreDNS on port `53`
3. No other outgoing traffic is allowed
4. Other *Pods* like `auditor` are not affected

The Hubble CLI is installed and can be used to check the policy verdicts.

> ℹ️ The HTTP `path` in a *CiliumNetworkPolicy* is a regular expression, use one which matches all paths starting with `/stock/`

Test commands:

```bash
k -n tagus exec deploy/reporter -- curl -m 3 inventory:8080/stock/42
k -n tagus exec deploy/reporter -- curl -m 3 -X DELETE inventory:8080/stock/42
k -n tagus exec deploy/reporter -- curl -m 3 inventory:8080/admin
k -n tagus exec deploy/reporter -- curl -m 3 auditor
k -n tagus exec deploy/auditor -- curl -m 3 -X DELETE inventory:8080/stock/42
```

➡️ [Jump to the answer of Question 9](#a9)

---

<a id="q10"></a>
### Question 10 – tcpdump a Pod and find the receiver


- **Host:** `ssh ckne9348`
- **Topics:** tcpdump Man Page · Debug Running Pods

> The screenshot of this question did not show the question number; the task path `/course/10/` identifies it as Q10.


There are various resources running in *Namespace* `volga`.

1. There is a *Pod* `inspect-me`. Use `tcpdump` to capture all traffic to and from this *Pod* for ~10 seconds and write the capture to `/course/10/capture.pcap`
2. There are *Deployments* `sender`, `receiver-1`, `receiver-2`, and `receiver-3`. The `sender` transmits code `b93fea46` to one of the receivers. Find which receiver *Deployment* receives the code and scale it down to 0 replicas

➡️ [Jump to the answer of Question 10](#a10)

---

<a id="q11"></a>
### Question 11 – Native sidecar with conntrack and capabilities


- **Host:** `ssh ckne1074`
- **Topics:** Sidecar Containers · Security Context


*StatefulSet* `collector` in *Namespace* `orinoco` should get a native sidecar container which logs the connection events of the *Pod* to stdout.

1. Add a sidecar container `audit` using image `alpine`. On startup it should install `conntrack-tools` and `iptables` via `apk`
2. The sidecar should activate connection tracking with `iptables -I OUTPUT 1 -m conntrack --ctstate NEW -j ACCEPT`
3. The sidecar should run `conntrack -E -o timestamp` to log all connection events
4. The sidecar should use `runAsUser: 0` and only the Linux capabilities it needs

> ℹ️ conntrack needs to run as root with elevated network privileges

➡️ [Jump to the answer of Question 11](#a11)

---

<a id="q12"></a>
### Question 12 – Gateway API Inference Extension


- **Host:** `ssh ckne4619`
- **Topics:** Inference Extension · InferencePool

> The screenshot of this question did not show the question number; the task path `/course/12/` identifies it as Q12.


The Gateway API Inference Extension is installed and *InferencePool* `vllm-sim` and *Gateway* `inference-gateway` exist in *Namespace* `elbe`.

1. Create *HTTPRoute* `llm-route` which attaches to the *Gateway* and routes all traffic to *InferencePool* `vllm-sim`
2. Create *InferenceObjective* `chat-high` with priority `10` referencing the *InferencePool*
3. Send a completion request to the model using the request body from `/course/12/payload.json`. Write the JSON response to `/course/12/completion.json`

You can send requests to the model API like this:

```bash
curl -X POST -H "Content-Type: application/json" -d @/course/12/payload.json ckne4619:30012/v1/completions
```

> ℹ️ The model servers are simulated, so completion contents will look artificial
>
> ℹ️ There is an *InferenceObjective* template at `/course/12/inferenceobjective.yaml` with placeholders that need to be replaced

##### Diagram (from the lab)

![Q12 diagram: HTTPRoute llm-route, InferencePool vllm-sim, InferenceObjective chat-high, Endpoint Picker, Model Pods](images/q12-inference-extension.png)

➡️ [Jump to the answer of Question 12](#a12)

---

<a id="q13"></a>
### Question 13 – externalTrafficPolicy and session affinity


- **Host:** `ssh ckne8532`
- **Topics:** Service · Virtual IPs and Service Proxies


The cluster has two nodes: `ckne8532` (`192.168.100.31`) and `ckne8532-node1` (`192.168.100.32`). There is a *Deployment* `gaming-stream` with a NodePort *Service* in *Namespace* `ganges`. Its *Pods* only run on node `ckne8532`. Streaming throughput should be improved for that *Service*:

1. External traffic arriving at a node should only be forwarded to *Pods* running on the same node, not cluster-wide
2. Connections from a particular client-IP should be passed to the same *Pod* each time, with a timeout of `3600` seconds

The NodePort can be tested from your main terminal, which is outside of the cluster:

```bash
curl 192.168.100.31:30013
curl 192.168.100.32:30013
```

> ℹ️ Test from the main terminal and not from a cluster node. On a node, Cilium already handles the NodePort traffic locally, so the traffic never arrives at the other node

➡️ [Jump to the answer of Question 13](#a13)

---

<a id="q14"></a>
### Question 14 – Policy audit mode, deny policies, Hubble AUDIT flows


- **Host:** `ssh ckne4619`
- **Topics:** Deny Policies · Creating Policies from Verdicts


There is the `messenger` *StatefulSet* in *Namespace* `yukon-messenger` serving a main API on port `2222` and an admin API on port `9999`. The Hubble CLI is installed and the Hubble UI is available at `http://ckne4619:30014`.

1. Enable the Cilium policy audit mode for the whole cluster using `cilium upgrade`
2. Add *CiliumNetworkPolicy* resources with deny rules for:
   - *Deployment* `client-v1` in *Namespace* `yukon-client` reaching `messenger` on any port
   - *Deployment* `client-v2` in *Namespace* `yukon-client` reaching `messenger` on the admin port `9999`, any other port like `2222` must not be denied
   - *StatefulSet* `messenger` reaching the internet, cluster-internal traffic must not be denied

   Any other traffic must not be affected by your new policies.
3. Use Hubble to confirm the three denied connections and write one flow with verdict `AUDIT` for each of them into `/course/14/audit.log`

Should cause `AUDIT`:

```bash
k -n yukon-client exec deploy/client-v1 -- curl -s -m 3 messenger.yukon-messenger:2222
k -n yukon-client exec deploy/client-v2 -- curl -s -m 3 messenger.yukon-messenger:9999
k -n yukon-messenger exec sts/messenger -- curl -s -m 3 http://1.1.1.1
```

Should not cause `AUDIT` and still work:

```bash
k -n yukon-client exec deploy/client-v2 -- curl -s -m 3 messenger.yukon-messenger:2222
k -n yukon-messenger exec sts/messenger -- curl -s -m 3 client-v2.yukon-client
```

➡️ [Jump to the answer of Question 14](#a14)

---

<a id="q15"></a>
### Question 15 – Cilium BGP Control Plane


- **Host:** `ssh ckne5291`
- **Topics:** BGP Control Plane Resources · LoadBalancer IP Address Management


The LoadBalancer *Services* in *Namespace* `tiber` have IPs from Cilium, but the data center network can't reach them. The Cilium BGP Control Plane is already enabled. Fill in the `___` sections of the three templates in `/course/15/` and create the resources, no others are needed:

1. Node `ckne5291` should peer with the router at `10.10.0.2` (ASN `65000`) using ASN `65001`
2. Only announce the LoadBalancer IPs of *Services* with label `exposure: external`, nothing else

Check the BGP setup on the cluster and on the router with:

```bash
cilium bgp peers
cilium bgp routes advertised ipv4 unicast
sudo podman exec router vtysh -c "show ip bgp"
```

> ℹ️ The router runs as Podman container `router` on node `ckne5291`, the node has IP `10.10.0.1` in the router network. The router and its configuration shouldn't be changed

##### Diagram (from the lab)

![Q15 diagram: CiliumBGPClusterConfig, PeerConfig, Advertisement, Service, IPPool and the FRR router](images/q15-bgp-control-plane.png)

➡️ [Jump to the answer of Question 15](#a15)

---

<a id="q16"></a>
### Question 16 – NetworkPolicy for a team CoreDNS


- **Host:** `ssh ckne5291`
- **Topics:** Network Policies · Customizing DNS Service


Team Loire runs their own CoreDNS instance in *Namespace* `loire-dns`. It resolves internal names like `db.loire.internal` and the *Pods* in *Namespaces* `loire-monitoring` and `loire-app` use it as their DNS server. Team Loire scrapes CoreDNS metrics using *Deployment* `dns-scraper` in *Namespace* `loire-monitoring`.

Create a *NetworkPolicy* `coredns` in *Namespace* `loire-dns` for the CoreDNS *Pods*:

1. DNS on port `53` (TCP and UDP) is only reachable from *Pods* in *Namespaces* `loire-monitoring` and `loire-app`
2. Metrics port `9153` is only reachable from *Deployment* `dns-scraper` in *Namespace* `loire-monitoring`
3. All other incoming traffic to the CoreDNS *Pods* is denied

You can test DNS resolution through the Loire CoreDNS like this:

```bash
k -n loire-app exec deploy/api -- nslookup db.loire.internal
```

> ℹ️ DNS resolution needs to keep working for all *Pods* in `loire-monitoring` and `loire-app` at all times

➡️ [Jump to the answer of Question 16](#a16)

---

<a id="q17"></a>
### Question 17 – initContainer with nftables NAT redirect


- **Host:** `ssh ckne2705`
- **Topics:** Init Containers · nftables NAT


*Deployment* `proxy-app` in *Namespace* `danube` is running nginx on port `80`. *Service* `proxy-svc` receives traffic on port `1234` and forwards to port `8080`, so it cannot reach nginx.

1. Add an *initContainer* to the *Deployment*. It should use image `alpine` and install `nftables` via `apk`
2. It should redirect incoming TCP traffic on port `8080` to port `80` (needs Linux capability to modify network rules)
3. Verify the connection on the *Service* via port `1234` works afterwards

> ℹ️ There are `nftables` rules that can be used at `/course/17/nft_rules` with placeholders `FROM_PORT` and `TO_PORT` that need to be replaced with the correct port numbers

➡️ [Jump to the answer of Question 17](#a17)

---

<a id="q18"></a>
### Question 18 – Gateway API: HTTPS termination and HTTP→HTTPS redirect


- **Host:** `ssh ckne9348`
- **Topics:** TLS Configuration · HTTP Redirects and Rewrites


*Gateway* `web` in *Namespace* `ebro-gateway` exposes *Deployment* `shop` in *Namespace* `ebro-shop` for hostname `shop.ebro.internal` via *HTTPRoute* `shop`. Implement HTTPS termination:

1. Create TLS *Secret* `shop-tls` in *Namespace* `ebro-shop` from cert files `/course/18/shop.crt` and `/course/18/shop.key`
2. Add listener `https` on port `443` to the *Gateway* which terminates TLS using that *Secret*. Create the required *ReferenceGrant* in *Namespace* `ebro-shop`
3. *HTTPRoute* `shop` should only be served on the `https` listener. Create *HTTPRoute* `shop-redirect` in *Namespace* `ebro-shop` which redirects requests on the `http` listener to HTTPS with status `301`
4. *Deployment* `importer` in *Namespace* `ebro-import` still calls the shop using HTTP. Find its redirected requests in the access logs of the Envoy proxy of the *Gateway* and write only these log entries into `/course/18/access.log`

> ℹ️ Hostname `shop.ebro.internal` resolves to the *Gateway*'s LoadBalancer IP on the node. Test with `curl -L --cacert /course/18/ca.crt http://shop.ebro.internal`

➡️ [Jump to the answer of Question 18](#a18)

---

<a id="q19"></a>
### Question 19 – CoreDNS: query logging and rewrite


- **Host:** `ssh ckne8532`
- **Topics:** Customizing DNS Service · CoreDNS Plugins


In *Namespace* `indus` the *Deployment* `dashboard` keeps calling the hostname `legacy-api.indus`, but it fails because the actual backend *Service* is named `api`. You cannot change the `dashboard` *Deployment*, so fix this in CoreDNS:

1. Enable query logging in CoreDNS
2. Add a rewrite so that `legacy-api.indus.svc.cluster.local` resolves to *Service* `api`
3. Collect CoreDNS log lines that show the rewritten queries and write them into `/course/19/coredns.log`

> ℹ️ There is a CoreDNS template at `/course/19/corefile-snippet`

➡️ [Jump to the answer of Question 19](#a19)

---

<a id="q20"></a>
### Question 20 – Service without selector + manual EndpointSlice


- **Host:** `ssh ckne5291`
- **Topics:** Service · EndpointSlices


There are three *Namespaces*:

- `tigris-east-lb` contains a *Deployment* `monitor` which tries to reach `inspector.tigris-east-a:80`, but is failing.
- `tigris-east-a` is broken and the *Deployment* that should be running there is gone.
- `tigris-east-b` contains a working *Deployment* `inspector` with *Service* `inspector`.

Let's assume you're not able to change anything in `tigris-east-lb` and *Pods* cannot be created in `tigris-east-a`.

As a temporary fast fix so that `monitor` reaches `inspector.tigris-east-a:80` again:

1. Create a *Service* `inspector` in `tigris-east-a` without selector
2. Create a matching *EndpointSlice* which points to all *Pods* of *Deployment* `inspector` in `tigris-east-b`

Do not alter any existing resources.

➡️ [Jump to the answer of Question 20](#a20)

---

## Part 2 – Answers

<a id="a1"></a>
### Answer 1 – Per-Service load balancing algorithm (Maglev)

**Idea:** Cilium normally uses one global LB algorithm. The Helm value `loadBalancer.algorithmAnnotation` lets each Service choose its own via the annotation `service.cilium.io/lb-algorithm`.

##### 1. Edit the values file

```bash
ssh ckne1074
sudo vi /course/1/values.yaml      # (or vim/nano)
```

Add (merge into an existing `loadBalancer:` block if there is one):

```yaml
loadBalancer:
  algorithmAnnotation: true
```

##### 2. Apply to the existing installation

```bash
helm upgrade cilium cilium/cilium -n kube-system -f /course/1/values.yaml
# or: cilium upgrade -f /course/1/values.yaml   (check `cilium upgrade --help` for the exact flag)
```

Make sure the agents pick up the new config:

```bash
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium
```

##### 3. Annotate the Service

```bash
kubectl -n rhine annotate svc backend-svc service.cilium.io/lb-algorithm=maglev
```

#### Verify

```bash
kubectl -n kube-system exec ds/cilium -- cilium-dbg service list        # backend-svc entry shows algorithm Maglev
kubectl -n kube-system exec ds/cilium -- cilium-dbg bpf lb maglev list  # a maglev table exists for the service
kubectl -n rhine get svc backend-svc -o yaml | grep lb-algorithm
```

#### Gotchas

- Only changing the annotation without enabling `algorithmAnnotation` does nothing.
- Agents must be restarted/rolled after the upgrade, otherwise they run with the old config.
⬆️ [Back to Question 1](#q1)

---

<a id="a2"></a>
### Answer 2 – Additional NetworkPolicies in a locked-down Namespace

**Idea:** The existing policy denies everything (ingress **and** egress) for all Pods. So every connection needs **both ends** opened:

| Connection | Needs |
|---|---|
| payments → CoreDNS | egress on `payments` |
| payments → database:5432 | egress on `payments` **and** ingress on `database` |
| checkout → payments:8080 | ingress on `payments` (checkout's own namespace is not locked) |
| analytics → payments:9090 | ingress on `payments` |

First check the real labels – the YAML below assumes `app=<name>`:

```bash
kubectl -n congo-payments get pods --show-labels
kubectl -n kube-system get pods --show-labels | grep dns     # k8s-app=kube-dns
```

```yaml
# 1) payments egress: DNS + database
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: payments-egress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: payments
  policyTypes: [Egress]
  egress:
  - to:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: kube-system
      podSelector:
        matchLabels:
          k8s-app: kube-dns
    ports:
    - {protocol: UDP, port: 53}
    - {protocol: TCP, port: 53}
  - to:
    - podSelector:
        matchLabels:
          app: database
    ports:
    - {protocol: TCP, port: 5432}
---
# 2) database ingress from payments
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: database-ingress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: database
  policyTypes: [Ingress]
  ingress:
  - from:
    - podSelector:
        matchLabels:
          app: payments
    ports:
    - {protocol: TCP, port: 5432}
---
# 3) payments ingress from checkout (8080) and analytics (9090)
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: payments-ingress
  namespace: congo-payments
spec:
  podSelector:
    matchLabels:
      app: payments
  policyTypes: [Ingress]
  ingress:
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: congo-checkout
      podSelector:
        matchLabels:
          app: checkout
    ports:
    - {protocol: TCP, port: 8080}
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: congo-analytics
      podSelector:
        matchLabels:
          app: analytics
    ports:
    - {protocol: TCP, port: 9090}
```

```bash
kubectl apply -f policies.yaml
```

#### Verify

Run the four test commands from the scenario – all must succeed.

#### Gotchas

- `namespaceSelector` and `podSelector` in the **same** list item = AND. In separate items = OR.
- Forgetting the `database` **ingress** rule is the classic miss (payments egress alone is not enough).
- Don't touch the existing deny-all policy or other namespaces.
⬆️ [Back to Question 2](#q2)

---

<a id="a3"></a>
### Answer 3 – Istio ambient mesh, waypoint and AuthorizationPolicy

##### 1. Add the namespace to ambient

```bash
kubectl label namespace seine istio.io/dataplane-mode=ambient
```

##### 2. Route the Service through the waypoint

```bash
kubectl -n seine label service ledger istio.io/use-waypoint=waypoint
```

(Check the waypoint is ready: `kubectl -n seine get gateway waypoint` → `PROGRAMMED True`.)

##### 3. AuthorizationPolicy attached to the Service (L7 → enforced at the waypoint)

```yaml
apiVersion: security.istio.io/v1
kind: AuthorizationPolicy
metadata:
  name: ledger
  namespace: seine
spec:
  targetRefs:
  - group: ""
    kind: Service
    name: ledger
  action: ALLOW
  rules:
  - from:
    - source:
        principals: ["cluster.local/ns/seine/sa/billing"]
    to:
    - operation:
        paths: ["/payments/*"]
  - from:
    - source:
        principals: ["cluster.local/ns/seine/sa/analytics"]
    to:
    - operation:
        methods: ["GET"]
```

```bash
kubectl apply -f ledger-authz.yaml
```

An `ALLOW` policy with rules means **everything not matched is denied**, which satisfies "every other request denied".

#### Verify

| Command | Expected |
|---|---|
| billing POST `/payments/7` | allowed |
| billing DELETE `/admin` | `RBAC: access denied` (403) |
| analytics GET `/reports` | allowed |
| analytics POST `/reports` | `RBAC: access denied` (403) |

#### Gotchas

- L7 fields (`methods`, `paths`) only work when the policy is enforced **at a waypoint** → use `targetRefs` (Service or Gateway), **not** `selector`.
- Without the `istio.io/use-waypoint` label on the Service, traffic bypasses the waypoint and L7 rules are ignored/rejected.
- Principal format: `<trust-domain>/ns/<namespace>/sa/<serviceaccount>`.
⬆️ [Back to Question 3](#q3)

---

<a id="a4"></a>
### Answer 4 – Fix targetPort, scale, LoadBalancer without NodePort (MetalLB)

##### 1. Find the real container port

```bash
kubectl -n thames get deploy req-multiple -o jsonpath='{.spec.template.spec.containers[*].ports}'
kubectl -n thames get svc req-multiple -o yaml
```

Alternatively `kubectl -n thames exec deploy/req-multiple -- ss -tlnp` / check the image's listen port.

##### 2. Scale

```bash
kubectl -n thames scale deploy req-multiple --replicas=3
```

##### 3. Convert the Service

`allocateLoadBalancerNodePort: false` tells Kubernetes not to allocate NodePorts for a LoadBalancer Service (MetalLB doesn't need them).

```bash
kubectl -n thames get svc req-multiple -o yaml > svc.yaml
vi svc.yaml
```

Edit to (keep the existing `port`; set `targetPort` to the real port; **remove any `nodePort:` line**):

```yaml
spec:
  type: LoadBalancer
  allocateLoadBalancerNodePort: false
  ports:
  - port: 80            # keep whatever it was
    protocol: TCP
    targetPort: <REAL_CONTAINER_PORT>
```

```bash
kubectl replace -f svc.yaml
```

If the NodePort sticks around (see Verify), delete and recreate the Service from the edited YAML instead:

```bash
kubectl -n thames delete svc req-multiple && kubectl apply -f svc.yaml
```

#### Verify

```bash
kubectl -n thames get svc req-multiple      # TYPE LoadBalancer, EXTERNAL-IP from MetalLB, PORT(S) like 80/TCP (no 80:3xxxx)
kubectl -n thames get pods                  # 3 replicas Running
curl http://<EXTERNAL-IP>:<port>
```

#### Gotchas

- The PORT(S) column must read `80/TCP`, **not** `80:31234/TCP`.
- Strip `resourceVersion`, `uid`, `status` etc. from the exported YAML if you `apply` after delete.
⬆️ [Back to Question 4](#q4)

---

<a id="a5"></a>
### Answer 5 – WireGuard transparent encryption

##### 1. Enable WireGuard (keep existing values → `--reuse-values`)

```bash
cilium upgrade --reuse-values \
  --set encryption.enabled=true \
  --set encryption.type=wireguard
# helm alternative:
# helm upgrade cilium cilium/cilium -n kube-system --reuse-values \
#   --set encryption.enabled=true --set encryption.type=wireguard
```

Roll the agents so the config is active:

```bash
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium
kubectl -n kube-system exec ds/cilium -- cilium-dbg encrypt status   # Encryption: Wireguard, peers listed
```

##### 2. Capture the WireGuard packets on the node

Cilium's WireGuard listens on **UDP 51871**. Find the node's real NIC (the one with `192.168.x.x`):

```bash
ip -br addr
sudo tcpdump -i <NODE_NIC> -c 20 -w /course/5/encrypted.pcap udp port 51871
```

The client sends every few seconds, so wait until the capture ends (`-c 20` stops itself). Re-read to check:

```bash
sudo tcpdump -nn -r /course/5/encrypted.pcap | head
```

#### Verify

- `cilium-dbg encrypt status` shows WireGuard with the peer node.
- The pcap contains ≥ 10 UDP packets on port 51871 (payload not readable).

#### Gotchas

- Without `--reuse-values` you would wipe the existing Helm values.
- Capture on the **physical NIC**, not `cilium_wg0`/`any` – on `cilium_wg0` you'd see the *decrypted* traffic.
⬆️ [Back to Question 5](#q5)

---

<a id="a6"></a>
### Answer 6 – DaemonSet on the host network (node-exporter)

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

##### Query

In the Prometheus UI (`http://ckne5291:30006`), run:

```
node_network_info{device="cilium_host"}
```

Copy the output from the table view into the file:

```bash
vi /course/6/result.txt
```

(CLI alternative: `curl -sG http://ckne5291:30006/api/v1/query --data-urlencode 'query=node_network_info{device="cilium_host"}' > /course/6/result.txt`)

#### Verify

```bash
kubectl -n prometheus get pods -o wide -l app=node-exporter       # one per node, IPs == node IPs
curl -s http://<NODE_IP>:9100/metrics | head
kubectl -n prometheus exec ds/node-exporter -- nslookup kubernetes.default   # only if the image has nslookup
```

Prometheus UI → Status → Targets: node targets `UP`.

#### Gotchas

- `dnsPolicy: ClusterFirstWithHostNet` is the "DNS should still work" part.
- Tolerate control-plane taints, otherwise that node has no exporter.
- No `Service` allowed/needed – Prometheus scrapes the host IP directly.
⬆️ [Back to Question 6](#q6)

---

<a id="a7"></a>
### Answer 7 – Gateway API: GRPCRoute

##### 1. Restrict the listener to GRPCRoute (and allow other namespaces)

```bash
kubectl -n envoy-gateway get gateway eg -o yaml        # note the HTTP listener's name, e.g. "http"
kubectl -n envoy-gateway edit gateway eg
```

```yaml
spec:
  listeners:
  - name: http                 # keep the existing name/port/protocol
    port: 80
    protocol: HTTP
    allowedRoutes:
      namespaces:
        from: All              # route lives in "mekong", default is "Same" -> would be rejected
      kinds:
      - group: gateway.networking.k8s.io
        kind: GRPCRoute
```

##### 2. GRPCRoute in `mekong`

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: GRPCRoute
metadata:
  name: grpc-echo
  namespace: mekong
spec:
  parentRefs:
  - name: eg
    namespace: envoy-gateway
  rules:
  - backendRefs:
    - name: grpc-echo-svc
      port: 9000
```

```bash
kubectl apply -f grpcroute.yaml
```

#### Verify

```bash
kubectl -n mekong get grpcroute grpc-echo -o yaml | grep -A5 conditions     # Accepted: True, ResolvedRefs: True
kubectl -n envoy-gateway-system get svc                                      # find the NodePort of the gateway Service
grpcurl -plaintext ckne4619:<NodePort> yages.Echo.Ping                       # {"text":"pong"}
```

#### Gotchas

- `allowedRoutes.namespaces` defaults to `Same`; the route is in another namespace, so set `from: All` (or a selector), otherwise the route shows `Accepted: False`.
- No ReferenceGrant needed: the backend Service is in the **same** namespace as the route.
⬆️ [Back to Question 7](#q7)

---

<a id="a8"></a>
### Answer 8 – Cilium Egress Gateway

##### 1. Enable the feature

```bash
kubectl -n kube-system edit cm cilium-config
```

Add/set:

```yaml
data:
  enable-ipv4-egress-gateway: "true"
```

(Egress gateway also needs `kube-proxy-replacement: "true"` and `enable-bpf-masquerade: "true"` – check they are already set; if not, set them too.)

Restart so it takes effect:

```bash
kubectl -n kube-system rollout restart deploy/cilium-operator
kubectl -n kube-system rollout restart ds/cilium
kubectl -n kube-system rollout status ds/cilium
```

##### 2. The policy (fill the template `/course/8/egress-policy.yaml`)

```yaml
apiVersion: cilium.io/v2
kind: CiliumEgressGatewayPolicy
metadata:
  name: snake-egress
spec:
  selectors:
  - podSelector:
      matchLabels:
        app: exiter
        io.kubernetes.pod.namespace: snake
  destinationCIDRs:
  - 0.0.0.0/0
  excludedCIDRs:
  - 10.244.0.0/16
  - 10.96.0.0/12
  egressGateway:
    nodeSelector:
      matchLabels:
        node-role.kubernetes.io/control-plane: ""   # the master node (ckne2705)
    egressIP: 192.168.100.155
```

```bash
kubectl apply -f /course/8/egress-policy.yaml
```

#### Verify

```bash
kubectl -n kube-system get pods -l k8s-app=cilium -o wide          # pick the agent on the master node
kubectl -n kube-system exec <cilium-agent-on-master> -- cilium-dbg bpf egress list
# -> entries with the exiter pod IPs, dest 0.0.0.0/0, egress IP 192.168.100.155
```

#### Gotchas

- Pod selector needs `io.kubernetes.pod.namespace: snake` to be limited to that namespace.
- Operator **and** agents must restart after changing `cilium-config`.
- Excluded CIDRs keep in-cluster traffic out of the egress path.
⬆️ [Back to Question 8](#q8)

---

<a id="a9"></a>
### Answer 9 – Cilium Layer 7 egress policy

Check the pod labels first (the YAML assumes `app=<name>`):

```bash
kubectl -n tagus get pods --show-labels
```

```yaml
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: reporter-egress
  namespace: tagus
spec:
  endpointSelector:
    matchLabels:
      app: reporter
  egress:
  # 1) only GET /stock/... to inventory:8080
  - toEndpoints:
    - matchLabels:
        app: inventory
    toPorts:
    - ports:
      - port: "8080"
        protocol: TCP
      rules:
        http:
        - method: GET
          path: "/stock/.*"
  # 2) DNS only to CoreDNS on port 53
  - toEndpoints:
    - matchLabels:
        io.kubernetes.pod.namespace: kube-system
        k8s-app: kube-dns
    toPorts:
    - ports:
      - port: "53"
        protocol: ANY
```

```bash
kubectl apply -f reporter-egress.yaml
```

Because the policy selects only `reporter` and has only these egress rules, everything else from `reporter` is dropped (point 3), and `auditor` is untouched (point 4).

#### Verify

| Command | Expected |
|---|---|
| reporter GET `/stock/42` | works (200 / backend answer) |
| reporter DELETE `/stock/42` | `Access denied` (HTTP 403 from Cilium proxy) |
| reporter GET `/admin` | `Access denied` (403) |
| reporter → `auditor` | timeout (dropped) |
| auditor DELETE `/stock/42` | works |

```bash
cilium hubble port-forward &
hubble observe -n tagus --pod reporter --last 20      # FORWARDED / DROPPED / L7 verdicts
```

#### Gotchas

- `path` is a **regex**: `/stock/.*`, not `/stock/*`.
- If an egress rule exists, DNS must be explicitly allowed or `inventory:8080` won't even resolve.
- `method`/`path` rules only work with a `toPorts` block (they trigger the Envoy L7 proxy).
⬆️ [Back to Question 9](#q9)

---

<a id="a10"></a>
### Answer 10 – tcpdump a Pod and find the receiver

##### 1. Capture inside the Pod's network namespace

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

##### 2. Find the receiver that gets `b93fea46`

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

#### Verify

```bash
tcpdump -nn -r /course/10/capture.pcap | head      # packets present
kubectl -n volga get deploy                         # receiver-<N> 0/0
```

#### Gotchas

- Ephemeral containers can't be removed; pick a clear name (`-c debugger`).
- `tcpdump -i any` captures both directions of the Pod's traffic.
- Don't scale the wrong receiver – confirm the code string in a packet first.
- *(The exact traffic path in this lab isn't visible from the question; the approach above is the general method.)*
⬆️ [Back to Question 10](#q10)

---

<a id="a11"></a>
### Answer 11 – Native sidecar with conntrack and capabilities

**Idea:** A *native sidecar* = an entry in `initContainers` with `restartPolicy: Always`. It starts before the main containers and keeps running. `iptables` and `conntrack -E` need `NET_ADMIN`.

```bash
kubectl -n orinoco edit sts collector
```

Add under `spec.template.spec`:

```yaml
      initContainers:
      - name: audit
        image: alpine
        restartPolicy: Always            # <- makes it a native sidecar
        command: ["sh", "-c"]
        args:
        - |
          apk add --no-cache conntrack-tools iptables &&
          iptables -I OUTPUT 1 -m conntrack --ctstate NEW -j ACCEPT &&
          exec conntrack -E -o timestamp
        securityContext:
          runAsUser: 0
          capabilities:
            add: ["NET_ADMIN"]
```

(If iptables complains about raw sockets with the legacy backend, additionally add `NET_RAW`; usually `NET_ADMIN` alone is the minimal answer.)

The StatefulSet rolls its Pods automatically.

#### Verify

```bash
kubectl -n orinoco get pods                                 # collector-0 2/2 Running (sidecar counts)
kubectl -n orinoco logs collector-0 -c audit -f             # [timestamp] [NEW] / [UPDATE] ... events
kubectl -n orinoco get sts collector -o yaml | grep -B2 -A12 'name: audit'
```

#### Gotchas

- Must be in `initContainers` **with** `restartPolicy: Always`, not in `containers`.
- Use `exec` / keep `conntrack -E` as the foreground process so it logs to stdout and keeps the container alive.
- Don't use `privileged: true` – "only the capabilities it needs".
⬆️ [Back to Question 11](#q11)

---

<a id="a12"></a>
### Answer 12 – Gateway API Inference Extension

##### 1. HTTPRoute

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: llm-route
  namespace: elbe
spec:
  parentRefs:
  - name: inference-gateway
  rules:
  - matches:
    - path:
        type: PathPrefix
        value: /
    backendRefs:
    - group: inference.networking.k8s.io
      kind: InferencePool
      name: vllm-sim
```

##### 2. InferenceObjective (fill the template)

```yaml
apiVersion: inference.networking.x-k8s.io/v1alpha2
kind: InferenceObjective
metadata:
  name: chat-high
  namespace: elbe
spec:
  priority: 10
  poolRef:
    group: inference.networking.k8s.io
    name: vllm-sim
```

Use the **apiVersion/group values from the template file** if they differ (`kubectl api-resources | grep -i inference` shows what's installed).

```bash
kubectl apply -f httproute.yaml
kubectl apply -f /course/12/inferenceobjective.yaml     # after replacing the placeholders
```

##### 3. Send the request

```bash
curl -X POST -H "Content-Type: application/json" \
  -d @/course/12/payload.json ckne4619:30012/v1/completions \
  -o /course/12/completion.json
cat /course/12/completion.json
```

#### Verify

```bash
kubectl -n elbe get httproute llm-route -o yaml | grep -A6 conditions      # Accepted + ResolvedRefs True
kubectl -n elbe get inferenceobjective chat-high
cat /course/12/completion.json                                              # JSON with "choices"
```

#### Gotchas

- The route's backendRef is an `InferencePool` (group `inference.networking.k8s.io`), **not** a Service.
- `poolRef` links the objective to the pool; `priority` is an integer.
⬆️ [Back to Question 12](#q12)

---

<a id="a13"></a>
### Answer 13 – externalTrafficPolicy and session affinity

- Requirement 1 → `spec.externalTrafficPolicy: Local`
- Requirement 2 → `spec.sessionAffinity: ClientIP` + `spec.sessionAffinityConfig.clientIP.timeoutSeconds: 3600`

```bash
kubectl -n ganges get svc            # find the NodePort Service name (30013)

kubectl -n ganges patch svc <SERVICE_NAME> --type=merge -p '{
  "spec": {
    "externalTrafficPolicy": "Local",
    "sessionAffinity": "ClientIP",
    "sessionAffinityConfig": {"clientIP": {"timeoutSeconds": 3600}}
  }
}'
```

#### Verify

From the **main terminal** (outside the cluster):

```bash
curl 192.168.100.31:30013     # works (node has local Pods)
curl 192.168.100.32:30013     # hangs / fails (no local Pods, traffic is NOT forwarded to the other node)
```

```bash
kubectl -n ganges get svc <SERVICE_NAME> -o yaml | grep -E 'externalTrafficPolicy|sessionAffinity|timeoutSeconds'
```

#### Gotchas

- With `Local`, nodes without Pods drop NodePort traffic – that's the expected result for `.32`.
- Default affinity timeout is 10800 s, so you must set 3600 explicitly.
- `Local` also preserves the client source IP.
⬆️ [Back to Question 13](#q13)

---

<a id="a14"></a>
### Answer 14 – Policy audit mode, deny policies, Hubble AUDIT flows

##### 1. Enable audit mode

```bash
cilium upgrade --reuse-values --set policyAuditMode=true
kubectl -n kube-system rollout status ds/cilium
```

In audit mode, deny verdicts are only **logged** as `AUDIT` – traffic still flows.

##### 2. Policies

Check labels first (YAML assumes `app=<name>`): `kubectl get pods -A --show-labels | grep -E 'client|messenger'`

```yaml
# client-v1 -> messenger, any port
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: deny-client-v1
  namespace: yukon-client
spec:
  endpointSelector:
    matchLabels:
      app: client-v1
  egressDeny:
  - toEndpoints:
    - matchLabels:
        app: messenger
        io.kubernetes.pod.namespace: yukon-messenger
---
# client-v2 -> messenger, only port 9999
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: deny-client-v2-admin
  namespace: yukon-client
spec:
  endpointSelector:
    matchLabels:
      app: client-v2
  egressDeny:
  - toEndpoints:
    - matchLabels:
        app: messenger
        io.kubernetes.pod.namespace: yukon-messenger
    toPorts:
    - ports:
      - port: "9999"
        protocol: TCP
---
# messenger -> internet (world entity = everything outside the cluster)
apiVersion: cilium.io/v2
kind: CiliumNetworkPolicy
metadata:
  name: deny-messenger-internet
  namespace: yukon-messenger
spec:
  endpointSelector:
    matchLabels:
      app: messenger
  egressDeny:
  - toEntities:
    - world
```

```bash
kubectl apply -f deny-policies.yaml
```

##### 3. Generate traffic and capture the AUDIT flows

```bash
cilium hubble port-forward &
# run the three "should cause AUDIT" commands, then:
hubble observe --verdict AUDIT --since 5m
```

Write one flow per connection (client-v1→messenger:2222, client-v2→messenger:9999, messenger→1.1.1.1:80) into the file:

```bash
hubble observe --verdict AUDIT --since 5m > /course/14/audit.log
# then trim so exactly one line per connection remains (vi /course/14/audit.log)
```

#### Verify

- The three AUDIT commands still return data (audit mode doesn't drop) and show up in `hubble observe --verdict AUDIT`.
- The two "should not cause AUDIT" commands do **not** appear with verdict AUDIT.

#### Gotchas

- `egressDeny` (not `egress`) is the deny rule; without `toPorts` it means all ports.
- Use `toEntities: world` for "internet only" – a plain `0.0.0.0/0` CIDR would also match cluster IPs.
- `--reuse-values` keeps the existing Helm config.
- Remove duplicates from `audit.log` – exactly one flow per denied connection.
⬆️ [Back to Question 14](#q14)

---

<a id="a15"></a>
### Answer 15 – Cilium BGP Control Plane

Fill the blanks in the three templates in `/course/15/` (keep the template's names/labels where they are already given). The resulting content:

```yaml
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
        name: bgp-peer           # must equal the PeerConfig name
---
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
        advertise: bgp           # must equal the label on the Advertisement
---
apiVersion: cilium.io/v2
kind: CiliumBGPAdvertisement
metadata:
  name: lb-advertisement
  labels:
    advertise: bgp
spec:
  advertisements:
  - advertisementType: Service
    service:
      addresses:
      - LoadBalancerIP
    selector:                    # only Services labelled exposure=external
      matchLabels:
        exposure: external
```

```bash
kubectl apply -f /course/15/        # or the three files individually
```

#### Verify

```bash
cilium bgp peers                                   # session to 10.10.0.2 -> established
cilium bgp routes advertised ipv4 unicast          # only IPs of Services with exposure=external
sudo podman exec router vtysh -c "show ip bgp"     # router learned those routes via 10.10.0.1
kubectl -n tiber get svc --show-labels
```

#### Gotchas

- The chain of references must match: ClusterConfig `peerConfigRef.name` → PeerConfig `metadata.name`; PeerConfig `advertisements.matchLabels` → Advertisement `metadata.labels`.
- Service selector must be specific (`exposure: external`) – don't use a catch-all selector or all LB IPs get announced.
- `peerASN` is the router's (65000), `localASN` is ours (65001). Don't touch the router.
⬆️ [Back to Question 15](#q15)

---

<a id="a16"></a>
### Answer 16 – NetworkPolicy for a team CoreDNS

Look up the real labels first:

```bash
kubectl -n loire-dns get pods --show-labels                       # CoreDNS pod labels
kubectl -n loire-monitoring get pods --show-labels                # dns-scraper pod labels
```

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: coredns
  namespace: loire-dns
spec:
  podSelector:
    matchLabels:
      k8s-app: kube-dns              # <- use the CoreDNS pod label from above
  policyTypes: [Ingress]
  ingress:
  # DNS from both namespaces (two separate "from" items = OR)
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-monitoring
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-app
    ports:
    - {protocol: UDP, port: 53}
    - {protocol: TCP, port: 53}
  # metrics only from dns-scraper (namespace AND pod = one item)
  - from:
    - namespaceSelector:
        matchLabels:
          kubernetes.io/metadata.name: loire-monitoring
      podSelector:
        matchLabels:
          app: dns-scraper           # <- scraper pod label
    ports:
    - {protocol: TCP, port: 9153}
```

```bash
kubectl apply -f coredns-netpol.yaml
```

Only `Ingress` is listed in `policyTypes`, so CoreDNS egress (upstream lookups etc.) is untouched. Anything not listed (e.g. other namespaces, port 9153 from other Pods) is denied.

#### Verify

```bash
kubectl -n loire-app exec deploy/api -- nslookup db.loire.internal         # works
# from any Pod in loire-monitoring: nslookup works
# metrics: only dns-scraper can reach <coredns-ip>:9153; other pods in loire-monitoring time out
```

#### Gotchas

- Same list item with `namespaceSelector` + `podSelector` = **AND**; separate items = **OR**.
- Port 9153 must **not** be open to everyone in `loire-monitoring`, only to `dns-scraper`.
- Open both TCP and UDP for 53.
⬆️ [Back to Question 16](#q16)

---

<a id="a17"></a>
### Answer 17 – initContainer with nftables NAT redirect

**Idea:** All containers in a Pod share one network namespace, so NAT rules created by an init container stay active for nginx. The init container needs `NET_ADMIN`. We redirect `8080 → 80` in the `prerouting` NAT hook.

##### 1. Render the rules (FROM_PORT=8080, TO_PORT=80)

```bash
cat /course/17/nft_rules            # look at the template
sed -e 's/FROM_PORT/8080/' -e 's/TO_PORT/80/' /course/17/nft_rules > /tmp/nft_rules
cat /tmp/nft_rules                  # should be roughly: tcp dport 8080 redirect to :80
```

The Pod can't read host files, so ship the rules as a ConfigMap:

```bash
kubectl -n danube create configmap nft-rules --from-file=nft_rules=/tmp/nft_rules
```

##### 2. Patch the Deployment

```bash
kubectl -n danube edit deploy proxy-app
```

```yaml
    spec:
      initContainers:
      - name: nft-redirect
        image: alpine
        command: ["sh", "-c", "apk add --no-cache nftables && nft -f /rules/nft_rules && nft list ruleset"]
        securityContext:
          capabilities:
            add: ["NET_ADMIN"]
        volumeMounts:
        - name: nft-rules
          mountPath: /rules
      volumes:
      - name: nft-rules
        configMap:
          name: nft-rules
      # (keep existing containers: / volumes: entries)
```

*(Without a ConfigMap you can inline the rule instead, if the template is the usual one:*

```sh
nft add table ip nat
nft 'add chain ip nat prerouting { type nat hook prerouting priority -100; }'
nft add rule ip nat prerouting tcp dport 8080 redirect to :80
```
*)*

##### 3. Verify through the Service

```bash
kubectl -n danube rollout status deploy proxy-app
kubectl -n danube logs deploy/proxy-app -c nft-redirect        # shows the ruleset
kubectl -n danube run tmp --rm -it --restart=Never --image=curlimages/curl -- curl -m 3 proxy-svc.danube:1234
# -> nginx welcome page
```

#### Gotchas

- Only `NET_ADMIN` is needed – no `privileged`.
- It must be an **initContainer** (runs once, rules live in the Pod's netns and persist).
- Replace *both* placeholders: `FROM_PORT=8080`, `TO_PORT=80`.
⬆️ [Back to Question 17](#q17)

---

<a id="a18"></a>
### Answer 18 – Gateway API: HTTPS termination and HTTP→HTTPS redirect

##### 1. TLS Secret

```bash
kubectl -n ebro-shop create secret tls shop-tls \
  --cert=/course/18/shop.crt --key=/course/18/shop.key
```

##### 2. HTTPS listener + ReferenceGrant

The Gateway (namespace `ebro-gateway`) references a Secret in another namespace (`ebro-shop`) → needs a ReferenceGrant **in the Secret's namespace**.

```bash
kubectl -n ebro-gateway get gateway web -o yaml        # see existing http listener
kubectl -n ebro-gateway edit gateway web
```

Add to `spec.listeners`:

```yaml
  - name: https
    port: 443
    protocol: HTTPS
    hostname: shop.ebro.internal
    tls:
      mode: Terminate
      certificateRefs:
      - kind: Secret
        name: shop-tls
        namespace: ebro-shop
    allowedRoutes:
      namespaces:
        from: All
```

```yaml
apiVersion: gateway.networking.k8s.io/v1beta1
kind: ReferenceGrant
metadata:
  name: allow-gateway-to-shop-tls
  namespace: ebro-shop
spec:
  from:
  - group: gateway.networking.k8s.io
    kind: Gateway
    namespace: ebro-gateway
  to:
  - group: ""
    kind: Secret
    name: shop-tls
```

##### 3. Route only on https + redirect route for http

Edit the existing route's parentRef so it only attaches to the `https` listener:

```bash
kubectl -n ebro-shop edit httproute shop
```

```yaml
spec:
  parentRefs:
  - name: web
    namespace: ebro-gateway
    sectionName: https
```

Create the redirect route:

```yaml
apiVersion: gateway.networking.k8s.io/v1
kind: HTTPRoute
metadata:
  name: shop-redirect
  namespace: ebro-shop
spec:
  parentRefs:
  - name: web
    namespace: ebro-gateway
    sectionName: http
  hostnames:
  - shop.ebro.internal
  rules:
  - filters:
    - type: RequestRedirect
      requestRedirect:
        scheme: https
        statusCode: 301
```

Test:

```bash
curl -L --cacert /course/18/ca.crt http://shop.ebro.internal      # 301 -> https -> shop content
curl -I http://shop.ebro.internal                                 # HTTP/1.1 301
```

##### 4. Extract the importer's redirected requests from Envoy's access log

The Gateway's Envoy proxy Pod runs in the controller namespace (for Envoy Gateway: `envoy-gateway-system`).

```bash
kubectl get pods -A | grep -i envoy                                  # find the proxy pod of Gateway "web"
kubectl -n ebro-import get pods -o wide                              # importer pod IP
kubectl -n envoy-gateway-system logs <envoy-proxy-pod> -c envoy | tail   # inspect the log format
```

Keep only the importer's 301 entries (match its Pod IP and/or user agent, whatever identifies it in the log format):

```bash
kubectl -n envoy-gateway-system logs <envoy-proxy-pod> -c envoy \
  | grep ' 301 ' | grep '<IMPORTER_POD_IP_or_USER_AGENT>' > /course/18/access.log
```

#### Verify

```bash
kubectl -n ebro-gateway get gateway web                              # PROGRAMMED True, https listener ResolvedRefs True
kubectl -n ebro-shop get httproute                                   # both Accepted
cat /course/18/access.log                                            # only importer's 301 lines
```

#### Gotchas

- ReferenceGrant goes into the **target** namespace (`ebro-shop`), `from` = Gateway in `ebro-gateway`.
- `sectionName` is what pins a route to a listener; `shop` → `https`, `shop-redirect` → `http`.
- The `access.log` must contain **only** the importer's redirected requests, not curl tests of your own.
- *(Envoy proxy pod namespace/name depends on the Gateway implementation in the lab – find it with `kubectl get pods -A`.)*
⬆️ [Back to Question 18](#q18)

---

<a id="a19"></a>
### Answer 19 – CoreDNS: query logging and rewrite

##### 1+2. Edit the Corefile

```bash
cat /course/19/corefile-snippet
kubectl -n kube-system edit cm coredns
```

In the `.:53 { ... }` block add `log` and the `rewrite` **before** the `kubernetes` plugin:

```
.:53 {
    errors
    log                                   # <- enable query logging
    health { lameduck 5s }
    ready
    rewrite stop {                        # <- rewrite query AND fix the answer name
        name regex legacy-api\.indus\.svc\.cluster\.local api.indus.svc.cluster.local
        answer name api\.indus\.svc\.cluster\.local legacy-api.indus.svc.cluster.local
    }
    kubernetes cluster.local in-addr.arpa ip6.arpa {
        pods insecure
        fallthrough in-addr.arpa ip6.arpa
        ttl 30
    }
    ...rest unchanged
}
```

A simpler form also works: `rewrite name legacy-api.indus.svc.cluster.local api.indus.svc.cluster.local` – but the `answer name` part avoids clients rejecting a reply whose name differs from the question.

Apply the change:

```bash
kubectl -n kube-system rollout restart deploy coredns
kubectl -n kube-system rollout status deploy coredns
```

##### 3. Generate and collect log lines

```bash
kubectl -n indus exec deploy/dashboard -- nslookup legacy-api.indus      # or wait for dashboard's own calls
kubectl -n kube-system logs -l k8s-app=kube-dns --tail=-1 \
  | grep -E 'legacy-api|api\.indus' > /course/19/coredns.log
cat /course/19/coredns.log
```

#### Verify

```bash
kubectl -n indus exec deploy/dashboard -- nslookup legacy-api.indus     # resolves to ClusterIP of Service "api"
kubectl -n indus get svc api
cat /course/19/coredns.log                                              # lines for legacy-api.indus.svc.cluster.local / api.indus...
```

#### Gotchas

- The pod resolves `legacy-api.indus` through its search path → the actual query name is `legacy-api.indus.svc.cluster.local`.
- `rewrite` must sit **before** `kubernetes` in the server block.
- Keep the rest of the Corefile untouched; restart (or wait for `reload`) after editing.
- Only keep relevant log lines in `coredns.log` (the rewritten queries).
⬆️ [Back to Question 19](#q19)

---

<a id="a20"></a>
### Answer 20 – Service without selector + manual EndpointSlice

**Idea:** A Service without selector gets no endpoints automatically. An `EndpointSlice` labelled `kubernetes.io/service-name: <service>` in the same namespace supplies them manually – here the Pod IPs from another namespace.

##### 1. Collect the info

```bash
kubectl -n tigris-east-b get pods -o wide -l <inspector-selector>     # all Pod IPs of the inspector Deployment
kubectl -n tigris-east-b get svc inspector -o yaml                    # targetPort = the port the pods listen on
kubectl -n tigris-east-b get deploy inspector -o jsonpath='{.spec.selector.matchLabels}'
```

##### 2. Service (no selector) + EndpointSlice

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

#### Verify

```bash
kubectl -n tigris-east-a get svc,endpointslice
kubectl -n tigris-east-lb exec deploy/monitor -- curl -s -m 3 inspector.tigris-east-a:80     # reads only; no changes
```

#### Gotchas

- The `kubernetes.io/service-name` label is mandatory – without it the slice is not attached.
- The EndpointSlice `port` is the **Pod's** port, not the Service port.
- Include **all** inspector Pods; Pod IPs change if Pods restart – hence "temporary fast fix".
- Don't touch `tigris-east-lb` or the existing resources in `tigris-east-b`.
⬆️ [Back to Question 20](#q20)

---
