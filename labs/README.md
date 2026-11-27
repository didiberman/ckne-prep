# Labs – technical reference

Every simulator question as a disposable Kubernetes environment on Hetzner Cloud, with a grader
and a readable reference solution. For a quick start see the [main README](../README.md).

## The `./lab` CLI

Requirements: `terraform` ≥ 1.6, `jq`, `ssh`, `curl`, and `gcloud` (the Hetzner token is read from
Secret Manager). Alternatively, set `HCLOUD_TOKEN`. The `hcloud` CLI is optional (used by
`status`/`nuke`). The script runs with macOS bash 3.2.

| Command | What it does |
|---|---|
| `./lab list` | all questions with host, number of VMs, topic |
| `./lab question q05` | print the task |
| `./lab up q05` | create the VMs, wait for the environment, print task + ssh commands |
| `./lab info q05` | IPs, ssh commands and expiry of a running lab |
| `./lab ssh q05 [cp\|worker1\|terminal]` | login shell with the task as login message (`./lab ssh q05 -- <cmd>` runs a command) |
| `./lab verify q05` | run the grader |
| `./lab solve q05` | apply the reference solution (asks first; `-y` skips the prompt) |
| `./lab down q05` | destroy the lab |
| `./lab test q05 [q06 … \| all] [--keep]` | up → grader must **FAIL** → solution → grader must **PASS** → down |
| `./lab status` | all running lab servers in the Hetzner project |
| `./lab nuke` | delete every resource labelled `ckne-lab` (asks first) |

Environment variables:

| Variable | Effect |
|---|---|
| `HCLOUD_TOKEN` | Hetzner API token (otherwise read from GCP) |
| `CKNE_GCP_PROJECT` / `CKNE_GCP_SECRET` | where the token lives (default `didiberman` / `hetzner_key`) |
| `CKNE_STATE_BUCKET` | keep Terraform state in this GCS bucket (needed to share labs with GitHub Actions) |
| `CKNE_GITHUB_USER` | install that GitHub user's public SSH keys (`github.com/<user>.keys`) |
| `CKNE_SSH_PUBLIC_KEYS` | install these public keys (one per line) |
| `CKNE_TTL_HOURS` | label the lab so the reaper destroys it after N hours (within ~10 min) |
| `CKNE_EXTRA_CIDRS` | extra source ranges for SSH/NodePorts (your current IP is always added) |
| `CKNE_LOCATIONS` | Hetzner locations to try (default `hel1 fsn1 nbg1`) |
| `CKNE_SERVER_TYPES` | server types to try (default `cx33 cx43 cpx32 ccx13`) |

## What a lab looks like

```
                 Hetzner private network 192.168.100.0/24 (interface enp0s8 on every VM)
  ┌───────────────────────┐   ┌──────────────────────────┐   ┌────────────────────┐
  │ <host>  .31           │   │ <host>-node1  .32        │   │ terminal  .10      │
  │ control plane + work  │   │ worker (Q05, Q13)        │   │ outside the cluster│
  │ kubeadm, Cilium, tools│   │                          │   │ (Q13 only)         │
  └───────────────────────┘   └──────────────────────────┘   └────────────────────┘
```

- Hostnames match the simulator (`ckne8532`, `ckne8532-node1`, …), and `/etc/hosts` resolves them.
  From the control plane, `ssh ckne8532-node1` / `ssh terminal` work.
- Kubernetes 1.37 (kubeadm, containerd 2, no kube-proxy) with Cilium 1.20 (kube-proxy
  replacement, VXLAN, BPF masquerading, Pod CIDR `10.244.0.0/16`, Service CIDR `10.96.0.0/12`),
  installed with Helm (release `cilium`, repo `cilium` already added).
- Login message with the task; `task`, `check`, `solution`, `files` on every node (see the
  [main README](../README.md#on-the-lab-vm)).
- Tools: `kubectl` (alias `k`, completion), `helm`, `cilium`, `hubble`, `tcpdump`, `tshark`, `dig`,
  `jq`, `crictl`, plus per question `istioctl`, `grpcurl`, `podman`.
- Firewall: SSH and NodePorts `30000-32767` only from your IP (plus `CKNE_EXTRA_CIDRS`).
  Prometheus (Q06, `:30006`) and Hubble UI (Q14, `:30014`) open in your browser at
  `http://<cp-ip>:<port>`.

Pinned versions are in [`common/versions.env`](common/versions.env).

## How it is built

| Piece | Role |
|---|---|
| `qNN/main.tf` | Terraform root of a question: hostname, workers, terminal, alias IPs |
| `terraform/modules/lab` | servers, private network, firewall, generated SSH key; uploads `common/` + the question's `setup.sh`, `cilium-values.yaml`, `files/` |
| `common/bootstrap.sh` | runs on every VM as `ckne-bootstrap.service`: configures the private NIC as `enp0s8` from the Hetzner metadata service, packages, kubeadm init/join, Cilium, then the question's `setup.sh` |
| `common/cilium-values.yaml` + `qNN/cilium-values.yaml` | base + question-specific Cilium Helm values (Hubble relay/UI, BGP, Istio prerequisites) |
| `qNN/setup.sh`, `qNN/files/` | the question's starting state: namespaces, workloads, templates in `/course/<n>/`, baselines for "don't change X" checks |
| `qNN/verify.sh` + `common/verify-lib.sh` | grader: one check per requirement, plus least-privilege and "nothing else changed" checks |
| `qNN/solution.sh` | reference solution written like an exam walkthrough |
| `common/ckne` | on-VM helper: colourful login message (task, files, commands), `task`, `check`, `solution`, `files` |

On the VM, the bootstrap's `motd` stage puts the task and the spoilers in `/root/ckne/`
(`TASK.md`, `solution.sh`, `answer.md`, `verify.sh`) and installs [`common/ckne`](common/ckne).
That provides the login message and the `task`, `check`, `solution` and `files` commands, and
replaces Ubuntu's default login messages. `./lab verify` / `solve` still use the copies from your
checkout, uploaded to a temporary file and run from there.

Progress and logs on a VM: `/var/lib/ckne/status` (`running:<stage>` / `ready` / `failed:<stage>`)
and `/var/log/ckne-bootstrap.log`.

## Testing

`./lab test <q>` checks a lab works: the grader must fail on the fresh environment and pass after
the reference solution. Run labs **one at a time** (cost, and Hetzner account limits). In CI this is
the manual `labs-e2e` workflow.

Last full run (2026-11-25, Kubernetes 1.37.2, Cilium 1.20.3). Grader score before → after the
solution:

| Lab | Before | After | | Lab | Before | After |
|---|---|---|---|---|---|---|
| q01 | 5/10 | 10/10 | | q11 | 2/13 | 13/13 |
| q02 | 10/15 | 15/15 | | q12 | 0/10 | 10/10 |
| q03 | 5/13 | 13/13 | | q13 | 3/8 | 8/8 |
| q04 | 1/8 | 8/8 | | q14 | 5/14 | 14/14 |
| q05 | 3/10 | 10/10 | | q15 | 1/9 | 9/9 |
| q06 | 2/12 | 12/12 | | q16 | 8/15 | 15/15 |
| q07 | 0/7 | 7/7 | | q17 | 2/7 | 7/7 |
| q08 | 2/11 | 11/11 | | q18 | 2/13 | 13/13 |
| q09 | 6/14 | 14/14 | | q19 | 4/12 | 12/12 |
| q10 | 1/6 | 6/6 | | q20 | 4/10 | 10/10 |

The graders also catch typical wrong answers, e.g. Q14 rejects deny-only policies because it sees
DNS AUDITed, and Q08 rejects a policy that also selects `app=exiter` Pods in other namespaces.

## GitHub Actions

| Workflow | Trigger | What it does |
|---|---|---|
| `lab-up` | manual: `questions` (1–3), `ttl_hours`, `my_ip` | refuses if more than 3 labs would run; creates each lab in parallel with remote state; installs your GitHub keys + `CKNE_SSH_PUBLIC_KEYS`; run summary = ssh commands + task |
| `lab-down` | manual: `questions` or `all` | `terraform destroy`, then deletes any leftovers by label |
| `lab-reaper` | manual, plus daily backup | destroys labs whose `ckne-expires` label is in the past. The real reaper runs in GCP every 10 min (below) |
| `labs-e2e` | manual: `questions` | `./lab test` one lab at a time (2 h TTL in case the runner dies) |
| `labs-lint` | push/PR touching `labs/**` | terraform fmt + validate for every lab, shellcheck, bash syntax |
| `docs-check` | push/PR touching `questions/**` | `ALL-QUESTIONS-AND-ANSWERS.md` matches the question files |

Pushing documentation never creates VMs.

### GCP / GitHub setup (done once)

[`../ci/gcp-oidc`](../ci/gcp-oidc) creates, in project `didiberman`:

- Workload Identity pool `github-ckne-prep`. Only `didiberman/ckne-prep` can exchange tokens.
- Service account `ckne-labs-ci`, allowed to read the `hetzner_key` secret, use the state
  bucket and bill API calls to the project. Nothing else.
- Bucket `didiberman-ckne-labs-tfstate` (versioned, private). It holds lab state under
  `ckne-labs/qNN` and this config's own state under `ci/gcp-oidc`.
- **Lab reaper** ([`reaper.tf`](../ci/gcp-oidc/reaper.tf), [`reaper.py`](../ci/gcp-oidc/reaper.py)):
  Cloud Scheduler starts the Cloud Run job `ckne-lab-reaper` every 10 minutes. It deletes every lab
  whose `ckne-expires` label is in the past (servers, firewalls, networks, SSH keys, then the
  lab's state), so a 1-hour lab is gone at most ~10 minutes after it expires. Its own service
  account can only read the Hetzner secret and the state bucket. It runs on GCP because GitHub's
  scheduled workflows are best-effort: a `*/30` cron fired only every ~8 hours. Free-tier cost.
  Logs: `terraform -chdir=ci/gcp-oidc output -raw reaper_logs | sh`. Run now:
  `gcloud scheduler jobs run ckne-lab-reaper --location europe-west1 --project didiberman`.

Apply with `GOOGLE_CLOUD_QUOTA_PROJECT=didiberman terraform -chdir=ci/gcp-oidc apply`.

Repository variables used by the workflows:

```bash
gh variable set GCP_WIF_PROVIDER       --body "$(terraform -chdir=ci/gcp-oidc output -raw workload_identity_provider)"
gh variable set GCP_CI_SERVICE_ACCOUNT --body "$(terraform -chdir=ci/gcp-oidc output -raw service_account)"
gh variable set CKNE_STATE_BUCKET      --body "$(terraform -chdir=ci/gcp-oidc output -raw state_bucket)"
gh variable set CKNE_SSH_PUBLIC_KEYS   --body "$(cat ~/.ssh/id_rsa.pub)"
```

## Changing or adding a lab

1. Edit `qNN/setup.sh` (environment), `qNN/verify.sh` (one `check` per requirement) and
   `qNN/solution.sh`. Add `qNN/cilium-values.yaml` for Cilium settings, and `qNN/files/` for files
   the setup copies to `/course/<n>/`.
2. `./lab test qNN` locally, or `gh workflow run labs-e2e -f questions=qNN`.
3. A new question also needs `qNN/main.tf` (copy one and change `question`/`hostname`) and a
   line in `labs.tsv`.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `cx33 not available in …` | normal – the CLI tries the other locations and server types automatically |
| `resource_limit_exceeded` (Primary IP / shared vCPU) | too many servers at once – destroy a lab, or raise the limits in the Hetzner console |
| `failed:<stage>` while waiting | `./lab ssh <q> -- tail -50 /var/log/ckne-bootstrap.log` |
| `User project specified in the request is invalid` (GCS) | your gcloud ADC has another quota project. `./lab` sets `GOOGLE_CLOUD_QUOTA_PROJECT` when `CKNE_STATE_BUCKET` is set; for direct `terraform` use, export it yourself |
| `Permission denied (publickey)` on `ssh root@<ip>` | your key isn't on GitHub or in `CKNE_SSH_PUBLIC_KEYS`, or the lab is older than the key – use `./lab ssh` |
| lost track of labs | `./lab status`, then `./lab down <q>` or `./lab nuke` |

## Differences from the simulator

- Hetzner private networks are routed (no layer 2). LoadBalancer IPs (MetalLB, Cilium LB-IPAM)
  are reachable from the nodes, not from your laptop.
- Q07: the classic `yages` gRPC echo image only exists as a Docker schema-1 manifest, which
  containerd 2 no longer pulls. Setup converts it with `skopeo` and imports it.
- Q12 uses Istio as the inference gateway and GIE v1.5.0. That's the last release with
  `InferenceObjective` as `inference.networking.x-k8s.io/v1alpha2`, like the exam template;
  upstream has since moved it to `llm-d.ai`.
- Q10 picks the receiver of the code at random on every `up`.
- Q15's router is FRR in podman (netavark backend, so Cilium doesn't remove its network).
