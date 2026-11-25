# CKNE Simulator – Questions & Worked Answers

All 20 questions of the Cilium / Kubernetes-networking exam simulator, extracted one by one from the screenshots (verbatim scenario text), each with a worked answer below it.

Every question lives in its own file in [`questions/`](./questions). Each file has the same layout:

1. **Host / Topics** – which node to `ssh` to and the doc topics
2. **Scenario (as given)** – the question text as shown in the simulator
3. **Answer** – the idea, commands and YAML, step by step
4. **Verify** – how to check it worked
5. **Gotchas** – the usual traps

**All in one file:** [ALL-QUESTIONS-AND-ANSWERS.md](ALL-QUESTIONS-AND-ANSWERS.md) – all 20 questions first, all answers at the bottom (with jump links between each question and its answer). It is generated from the per-question files – edit those, then run `python3 scripts/build-all-in-one.py`.

## Hands-on labs

Every question can be practised on a real, disposable cluster on Hetzner Cloud, with a grader:

```
cd labs
./lab up q05      # build the environment of question 5
./lab ssh q05     # work on it
./lab verify q05  # grade it
./lab down q05    # destroy it
```

Labs can also be started from GitHub Actions (`lab-up`, up to 3 at a time). See [labs/README.md](labs/README.md).

## Index

| # | Topic | Host | File |
|---|---|---|---|
| 1 | Cilium per-Service LB algorithm (Maglev) | ckne1074 | [q01](questions/q01-cilium-maglev-lb-algorithm.md) |
| 2 | NetworkPolicies in a locked-down namespace | ckne8532 | [q02](questions/q02-network-policies-congo-payments.md) |
| 3 | Istio ambient, waypoint, AuthorizationPolicy | ckne9348 | [q03](questions/q03-istio-ambient-waypoint.md) |
| 4 | Service `targetPort`, scale, LoadBalancer w/o NodePort (MetalLB) | ckne2705 | [q04](questions/q04-service-loadbalancer-metallb.md) |
| 5 | WireGuard transparent encryption + tcpdump | ckne8532 | [q05](questions/q05-cilium-wireguard-encryption.md) |
| 6 | DaemonSet on host network (node-exporter) + Prometheus query | ckne5291 | [q06](questions/q06-daemonset-node-exporter.md) |
| 7 | Gateway API GRPCRoute | ckne4619 | [q07](questions/q07-gateway-api-grpcroute.md) |
| 8 | Cilium Egress Gateway | ckne2705 | [q08](questions/q08-cilium-egress-gateway.md) |
| 9 | Cilium L7 (HTTP) egress policy | ckne1074 | [q09](questions/q09-cilium-l7-policy-hubble.md) |
| 10 | tcpdump a Pod, find receiver of a code | ckne9348 | [q10](questions/q10-tcpdump-debug-pod.md) |
| 11 | Native sidecar with conntrack + capabilities | ckne1074 | [q11](questions/q11-native-sidecar-conntrack.md) |
| 12 | Gateway API Inference Extension | ckne4619 | [q12](questions/q12-inference-extension.md) |
| 13 | `externalTrafficPolicy: Local` + ClientIP affinity | ckne8532 | [q13](questions/q13-service-external-traffic-policy.md) |
| 14 | Policy audit mode, deny policies, Hubble AUDIT | ckne4619 | [q14](questions/q14-cilium-audit-mode-deny-policies.md) |
| 15 | Cilium BGP Control Plane | ckne5291 | [q15](questions/q15-cilium-bgp-control-plane.md) |
| 16 | NetworkPolicy for a team CoreDNS | ckne5291 | [q16](questions/q16-networkpolicy-coredns-loire.md) |
| 17 | initContainer with nftables redirect | ckne2705 | [q17](questions/q17-initcontainer-nftables-redirect.md) |
| 18 | Gateway API TLS termination + HTTP→HTTPS redirect | ckne9348 | [q18](questions/q18-gateway-api-tls-redirect.md) |
| 19 | CoreDNS logging + rewrite | ckne8532 | [q19](questions/q19-coredns-rewrite-and-logging.md) |
| 20 | Service without selector + manual EndpointSlice | ckne5291 | [q20](questions/q20-service-without-selector-endpointslice.md) |

## Quick cheat-sheet (recurring patterns)

| Need | Use |
|---|---|
| Re-apply Helm values without losing config | `cilium upgrade --reuse-values --set …` / `helm upgrade … --reuse-values` |
| Make a Cilium config change active | `kubectl -n kube-system rollout restart ds/cilium` (and `deploy/cilium-operator` for operator settings) |
| Cilium agent debug | `kubectl -n kube-system exec ds/cilium -- cilium-dbg …` |
| Hubble flows | `cilium hubble port-forward &` then `hubble observe …` |
| Native sidecar | `initContainers:` entry with `restartPolicy: Always` |
| Pod needs to change network rules | `securityContext.capabilities.add: ["NET_ADMIN"]` (not `privileged`) |
| Pod on the host network but cluster DNS | `hostNetwork: true` + `dnsPolicy: ClusterFirstWithHostNet` |
| NetworkPolicy selectors | `namespaceSelector` + `podSelector` in the **same** item = AND, **separate** items = OR |
| Cross-namespace Gateway → Secret / Service | `ReferenceGrant` in the **target** namespace |
| Pin a route to one listener | `parentRefs[].sectionName` |
| Namespace label for selectors | `kubernetes.io/metadata.name: <ns>` |

## Important notes

- **Every answer has been run end to end on the Hetzner labs in `labs/`** (setup → grader fails → solution → grader passes). They were not run against the real simulator clusters, though. Labels (`app=…`), exact resource names in templates, API versions of alpha CRDs, and interface names can differ there, so each file tells you what to look up first (`kubectl get … --show-labels`, `kubectl api-resources`, the templates in `/course/<n>/`).
- Questions 3, 9, 10 and 12 had no visible question number in the screenshots; I numbered them by position and by their `/course/<n>/` paths (see the note at the top of those files).
- Questions 12 and 15 included diagrams; the original diagram images are embedded in those question files (copies in [`images/`](./images)).
