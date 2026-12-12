# CKNE prep – questions, answers and real practice labs

Prep material for the Cilium / Kubernetes networking exam, based on the 20 simulator questions
and 9 Isovalent practice tasks:

- **Questions and worked answers.** The scenario text is verbatim from the simulator. Each answer covers the idea, commands, YAML, verification and gotchas.
- **A disposable lab for every question.** Each lab is a real kubeadm + Cilium cluster on Hetzner Cloud with the same hosts, namespaces, workloads, `/course/<n>/` templates and traps as the question, plus an **automatic grader**.
- **Tested answers.** Every answer was run end to end on its lab: the grader fails, the solution is applied, the grader passes.

## Start a lab

### Option A – from GitHub (nothing to install)

1. **Actions → `lab-up` → Run workflow**
   - `questions`: 1–3 questions, e.g. `q05 q12`
   - `ttl_hours`: destroyed automatically after this (default 4)
   - `my_ip` *(optional)*: your IP/CIDR. SSH and NodePorts are then only reachable from it. If empty, SSH is open but key-only.
2. When it's done (~3–8 min), the **run summary** shows `ssh root@<ip>` and the task.
3. Work on it: `ssh root@<ip>`. The login message shows the task, the files and the commands (see [On the lab VM](#on-the-lab-vm)).
4. Finished? **Actions → `lab-down`** (questions or `all`). If you forget, the reaper destroys it within ~10 minutes of `ttl_hours` running out.

At most 3 labs run at the same time.

### Option B – from your laptop

Needs `terraform`, `jq`, `ssh`, `curl`, and `gcloud` logged in (the Hetzner token is read from
GCP Secret Manager). Alternatively, set `HCLOUD_TOKEN`.

```bash
cd labs
./lab list            # the 20 questions
./lab up q05          # create the lab, then print the task
./lab ssh q05         # you are root on ckne8532
./lab verify q05      # grade your work: PASS/FAIL per requirement
./lab solve q05       # reference solution (spoiler)
./lab down q05        # destroy it
```

Labs started in GitHub can be used from the laptop too, because their Terraform state is in GCS:

```bash
export CKNE_STATE_BUCKET=didiberman-ckne-labs-tfstate
./lab info q05 && ./lab verify q05 && ./lab down q05
```

## On the lab VM

Logging in shows a colourful message with the task, where the files are, and the commands:

| Command | What it does |
|---|---|
| `task` | show the task again (same as the login message) |
| `check` | grade your work: PASS/FAIL per requirement |
| `solution` | show the reference solution (asks first) |
| `files` | list the task files |
| `k` | kubectl, with completion |

| Path | Content |
|---|---|
| `/course/<n>/` (`/root/exam/task<n>/` for a01–a09) | task files: templates, and where your results go |
| `/root/ckne/TASK.md` | the task |
| `/root/ckne/solution.sh` | reference solution, runnable with `bash` (spoiler) |
| `/root/ckne/answer.md` | worked answer with explanation and gotchas (spoiler) |
| `/root/ckne/verify.sh` | the grader behind `check` |

On Q05/Q13's worker and Q13's terminal, the message says which node to work on.

## SSH access

| Key | Where it lives | Used by |
|---|---|---|
| **Your own key** | private key only on your machine. Its public half is on your GitHub account (github.com/settings/keys) or in repo variable `CKNE_SSH_PUBLIC_KEYS` | plain `ssh root@<ip>` |
| **Per-lab key** | generated per lab, stored in the Terraform state (local, or GCS for GitHub-created labs) | `./lab ssh`, `./lab verify`, `./lab solve` |

**Another machine.** Create a key there (`ssh-keygen -t ed25519`) and add its public key to
your GitHub account, or append it to `CKNE_SSH_PUBLIC_KEYS` (one key per line). Labs created
after that accept it. Alternatively, clone the repo, log in with `gcloud`, set
`CKNE_STATE_BUCKET` and use `./lab ssh <q>`, which fetches the per-lab key from the state.

## Questions

| # | Topic | Host | VMs | Question + answer |
|---|---|---|---|---|
| 1 | Cilium per-Service LB algorithm (Maglev) | ckne1074 | 1 | [q01](questions/q01-cilium-maglev-lb-algorithm.md) |
| 2 | NetworkPolicies in a locked-down namespace | ckne8532 | 1 | [q02](questions/q02-network-policies-congo-payments.md) |
| 3 | Istio ambient, waypoint, AuthorizationPolicy | ckne9348 | 1 | [q03](questions/q03-istio-ambient-waypoint.md) |
| 4 | Service `targetPort`, scale, LoadBalancer w/o NodePort (MetalLB) | ckne2705 | 1 | [q04](questions/q04-service-loadbalancer-metallb.md) |
| 5 | WireGuard transparent encryption + tcpdump | ckne8532 | 2 | [q05](questions/q05-cilium-wireguard-encryption.md) |
| 6 | DaemonSet on host network (node-exporter) + Prometheus query | ckne5291 | 1 | [q06](questions/q06-daemonset-node-exporter.md) |
| 7 | Gateway API GRPCRoute | ckne4619 | 1 | [q07](questions/q07-gateway-api-grpcroute.md) |
| 8 | Cilium Egress Gateway | ckne2705 | 1 | [q08](questions/q08-cilium-egress-gateway.md) |
| 9 | Cilium L7 (HTTP) egress policy | ckne1074 | 1 | [q09](questions/q09-cilium-l7-policy-hubble.md) |
| 10 | tcpdump a Pod, find receiver of a code | ckne9348 | 1 | [q10](questions/q10-tcpdump-debug-pod.md) |
| 11 | Native sidecar with conntrack + capabilities | ckne1074 | 1 | [q11](questions/q11-native-sidecar-conntrack.md) |
| 12 | Gateway API Inference Extension | ckne4619 | 1 | [q12](questions/q12-inference-extension.md) |
| 13 | `externalTrafficPolicy: Local` + ClientIP affinity | ckne8532 | 2 + terminal | [q13](questions/q13-service-external-traffic-policy.md) |
| 14 | Policy audit mode, deny policies, Hubble AUDIT | ckne4619 | 1 | [q14](questions/q14-cilium-audit-mode-deny-policies.md) |
| 15 | Cilium BGP Control Plane | ckne5291 | 1 | [q15](questions/q15-cilium-bgp-control-plane.md) |
| 16 | NetworkPolicy for a team CoreDNS | ckne5291 | 1 | [q16](questions/q16-networkpolicy-coredns-loire.md) |
| 17 | initContainer with nftables redirect | ckne2705 | 1 | [q17](questions/q17-initcontainer-nftables-redirect.md) |
| 18 | Gateway API TLS termination + HTTP→HTTPS redirect | ckne9348 | 1 | [q18](questions/q18-gateway-api-tls-redirect.md) |
| 19 | CoreDNS logging + rewrite | ckne8532 | 1 | [q19](questions/q19-coredns-rewrite-and-logging.md) |
| 20 | Service without selector + manual EndpointSlice | ckne5291 | 1 | [q20](questions/q20-service-without-selector-endpointslice.md) |

### Isovalent practice tasks (A-01 – A-09)

A separate track from Isovalent's practice environment. Same lab system: `./lab up a05`, or
`a05` in the `lab-up` workflow, or for free on your own machine with
`labs/local/lab-local up a05` ([Lima](labs/README.md#local-labs-lima-no-cloud)). Task files live in
`/root/exam/task<n>/` instead of `/course/<n>/`.

| ID | Topic | Nodes | Question + answer |
|---|---|---|---|
| a01 | Install Cilium 1.20.4, cluster-pool IPAM `10.200.0.0/16` (cluster starts without CNI) | 2 | [a01](questions/isovalent/a01-install-cilium.md) |
| a02 | Repair a Service (endpoints listed, requests fail) | 1 | [a02](questions/isovalent/a02-repair-a-service.md) |
| a03 | HTTPRoute header-based canary (Envoy Gateway) | 1 | [a03](questions/isovalent/a03-httproute-canary.md) |
| a04 | Route an HTTPRoute through an InferencePool (Cilium 1.21 Gateway) | 1 | [a04](questions/isovalent/a04-inferencepool-route.md) |
| a05 | Fix a CiliumEgressGatewayPolicy (wrong source IP) | 2 | [a05](questions/isovalent/a05-egress-gateway-policy.md) |
| a06 | NetworkPolicy: only `app=client` may reach `server` | 1 | [a06](questions/isovalent/a06-networkpolicy-only-client.md) |
| a07 | Istio PeerAuthentication STRICT (sidecar mode) | 1 | [a07](questions/isovalent/a07-istio-peerauthentication-strict.md) |
| a08 | Restore pod connectivity with tcpdump + iptables (bridge CNI) | 1 | [a08](questions/isovalent/a08-restore-pod-connectivity.md) |
| a09 | Find the failing call with Istio tracing in Jaeger | 1 | [a09](questions/isovalent/a09-istio-tracing-jaeger.md) |

Each question file has the same layout: **Host / Topics**, **Scenario (as given)**, **Answer**,
**Verify**, **Gotchas**.

**[ALL-QUESTIONS-AND-ANSWERS.md](ALL-QUESTIONS-AND-ANSWERS.md)** has all questions first and all
answers at the bottom, with jump links. It is generated: edit the files in `questions/`, then run
`python3 scripts/build-all-in-one.py` (CI checks it is up to date).

## What testing on the labs changed

Running every answer against a real cluster found mistakes that only show up on current versions
(Kubernetes 1.37, Cilium 1.20). They are fixed in the answers:

| Q | Was | Correct |
|---|---|---|
| 1 | Helm `loadBalancer.algorithmAnnotation` (silently ignored) | `bpf.lbAlgorithmAnnotation`, merged into the existing `bpf:` block, then restart the agents |
| 4 | `allocateLoadBalancerNodePort` (silently dropped → NodePort anyway) | `allocateLoadBalancerNodePorts` (plural), and remove an already allocated `nodePort` |
| 8 | `enable-ipv4-egress-gateway` (CRD never appears) | `enable-egress-gateway` in `cilium-config`, then restart the operator and agents |
| 14 | deny-only CNPs (switch the Pod to default-deny → DNS etc. AUDITed) | add `enableDefaultDeny: {egress: false}` |
| 19 | `grep legacy-api` (also matches failed search-path lookups) | match exactly `legacy-api.indus.svc.cluster.local.` |

## Cheat-sheet (recurring patterns)

| Need | Use |
|---|---|
| Re-apply Helm values without losing config | `cilium upgrade --reuse-values --set …` / `helm upgrade … --reuse-values` |
| Make a Cilium config change active | `kubectl -n kube-system rollout restart ds/cilium` (and `deploy/cilium-operator` for operator settings) |
| Cilium agent debug | `kubectl -n kube-system exec ds/cilium -- cilium-dbg …` |
| Hubble flows | `cilium hubble port-forward &` then `hubble observe …` |
| Deny rules without default-deny | `enableDefaultDeny: {egress: false}` next to `egressDeny` |
| Native sidecar | `initContainers:` entry with `restartPolicy: Always` |
| Pod needs to change network rules | `securityContext.capabilities.add: ["NET_ADMIN"]` (not `privileged`) |
| Pod on the host network but cluster DNS | `hostNetwork: true` + `dnsPolicy: ClusterFirstWithHostNet` |
| NetworkPolicy selectors | `namespaceSelector` + `podSelector` in the **same** item = AND, **separate** items = OR |
| Cross-namespace Gateway → Secret / Service | `ReferenceGrant` in the **target** namespace |
| Pin a route to one listener | `parentRefs[].sectionName` |
| Namespace label for selectors | `kubernetes.io/metadata.name: <ns>` |

## Repository layout

```
questions/          one file per question (scenario + answer); isovalent/ = tasks a01-a09
images/             diagrams from the simulator (Q12, Q15)
labs/               the labs: ./lab CLI, Terraform module, bootstrap, qNN/{setup,verify,solution}
ci/gcp-oidc/        GCP side: OIDC identity pool, CI service account, state bucket, lab reaper
.github/workflows/  lab-up, lab-down, lab-reaper, labs-e2e, labs-lint, docs-check
scripts/            build-all-in-one.py
```

Details on how the labs work, all `./lab` commands and the CI setup are in
**[labs/README.md](labs/README.md)**.

## CI/CD

All workflows authenticate to GCP with **OIDC**. No credentials are stored in GitHub, and only
this repository can assume the CI identity.

| Workflow | Runs on | Cost |
|---|---|---|
| `labs-lint` | push/PR touching `labs/` | free – terraform fmt/validate, shellcheck |
| `docs-check` | push/PR touching `questions/` | free – all-in-one file up to date |
| `lab-up` / `lab-down` | manual | VMs while the lab exists |
| reaper | every 10 min, in GCP (Cloud Scheduler → Cloud Run job) | free tier. `lab-reaper` in GitHub is the manual/daily backup |
| `labs-e2e` | manual (`gh workflow run labs-e2e -f questions="q05"`) | one VM at a time |

Pushing docs never creates VMs.

## Costs

A lab node is a Hetzner `cx33` (4 vCPU / 8 GB, about €0.016 per hour). Most labs are one VM.
Forgotten labs are destroyed by the reaper within ~10 minutes of their TTL; `cd labs && ./lab status` lists anything running.

## Notes

- The labs reproduce the simulator as closely as possible, but the real exam clusters can differ
  in labels (`app=…`), template names, alpha CRD versions and interface names. Each answer says
  what to look up first (`kubectl get … --show-labels`, `kubectl api-resources`,
  `/course/<n>/`).
- Questions 3, 9, 10 and 12 had no visible number in the screenshots; they are numbered by
  position and by their `/course/<n>/` paths (see the note at the top of those files).
- The diagrams of Questions 12 and 15 are embedded in their question files (copies in
  [`images/`](./images)).
