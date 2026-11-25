# CKNE practice labs (Hetzner)

Every question of the simulator as a real, disposable Kubernetes environment:
kubeadm + Cilium (kube-proxy replacement) on Hetzner Cloud VMs, with the same
hostnames, namespaces, workloads, templates in `/course/<n>/` and traps as the
question, plus a grader.

```
./lab list              # all 20 questions
./lab up q05            # ~3-8 min: VMs + cluster + question environment, then prints the task
./lab ssh q05           # you are root on ckne8532 ('k' = kubectl, completion on)
./lab verify q05        # grade your work (PASS/FAIL per requirement)
./lab solve q05         # apply the reference solution (spoiler)
./lab down q05          # destroy everything of that lab
```

`./lab ssh q13 terminal` opens Q13's "main terminal" (a VM outside the cluster),
`./lab ssh q05 worker1` the second node. `./lab info q05` shows IPs and the ssh commands.

## How a lab is built

| Piece | What it does |
|---|---|
| `qNN/main.tf` | Terraform root for the question (host name, number of nodes, extra IPs) |
| `terraform/modules/lab` | Hetzner servers, private network `192.168.100.0/24`, firewall, SSH key, uploads the bundle |
| `common/bootstrap.sh` | On every VM: private NIC renamed to `enp0s8`, containerd, kubeadm, Cilium (Helm), tools |
| `qNN/cilium-values.yaml` | Question-specific Cilium values (Hubble UI, BGP, Istio prerequisites, ...) |
| `qNN/setup.sh` + `qNN/files/` | Builds the question's starting state |
| `qNN/verify.sh` | Grader. Streamed over SSH, **not** stored on the VM |
| `qNN/solution.sh` | Readable reference solution. Also streamed, never stored on the VM |

Pinned versions are in `common/versions.env` (Kubernetes 1.37, Cilium 1.20, Istio 1.32,
Envoy Gateway 1.10, Gateway API 1.7, Inference Extension 1.5, MetalLB 0.16).

## Testing the labs

`./lab test q05` = up → verify must **FAIL** → solution → verify must **PASS** → down.
Logs go to `labs/.results/`. Run them one at a time (Hetzner account limits).

### Last full test (2026-11-25, Kubernetes 1.37.2 / Cilium 1.20.3)

Grader score before the solution → after the solution (every lab must fail first, then pass):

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

Q14's grader also rejects the "deny-only policy" mistake (it sees DNS and other traffic AUDITed).

## GitHub Actions: up to 3 labs on demand

Workflows (all authenticate to GCP with **OIDC**, no stored credentials):

| Workflow | Trigger | What |
|---|---|---|
| `lab-up` | manual: questions (max 3), ttl_hours, my_ip | creates the labs; the run summary shows `ssh root@<ip>` and the task. Your GitHub account's public SSH keys are installed. |
| `lab-down` | manual: questions or `all` | destroys labs |
| `lab-reaper` | every 30 min | destroys labs older than their `ttl_hours` |
| `labs-e2e` | manual, or push to `main` touching a lab | `./lab test` for the affected labs, one at a time |
| `labs-lint` | push / PR touching `labs/` | terraform fmt/validate, shellcheck |

Doc-only changes (`*.md`, `questions/`) never trigger lab runs.

Terraform state of CI-created labs lives in GCS, so you can keep working on them from
your laptop:

```
export CKNE_STATE_BUCKET=didiberman-ckne-labs-tfstate
./lab ssh q05      # key comes from the remote state
./lab verify q05
./lab down q05
```

### One-time setup

```
cd ci/gcp-oidc
terraform init && terraform apply          # WIF pool + provider, CI service account, state bucket
gh variable set GCP_WIF_PROVIDER       --body "$(terraform output -raw workload_identity_provider)"
gh variable set GCP_CI_SERVICE_ACCOUNT --body "$(terraform output -raw service_account)"
gh variable set CKNE_STATE_BUCKET      --body "$(terraform output -raw state_bucket)"
gh variable set CKNE_SSH_PUBLIC_KEYS   --body "$(cat ~/.ssh/id_rsa.pub)"   # if your GitHub account has no SSH keys
```

The CI identity can only read the `hetzner_key` secret and read/write the state bucket,
and only workflows of `didiberman/ckne-prep` can assume it.

## Costs and limits

- A node is a `cx33` (4 vCPU / 8 GB, ~€0.016/h). When Hetzner is out of capacity the
  script falls back to `cx43`, `cpx32` or `ccx13` and other EU locations.
- Most labs are 1 VM. Q05 is 2 VMs and Q13 is 3. Three labs at once need the project's
  *Primary IP* and *shared vCPU* limits above the defaults. Raise them in the Hetzner console
  if `lab-up` reports `resource_limit_exceeded`.
- Forgotten labs: `./lab status` lists them, `./lab nuke` deletes everything labelled `ckne-lab`.

## Differences from the simulator

- Hetzner private networks are routed (no L2). LoadBalancer IPs (MetalLB / Cilium LB-IPAM)
  are reachable from the nodes, not from your laptop.
- Q12 uses Istio as the inference gateway and GIE v1.5.0. That's the last release that ships
  `InferenceObjective` as `inference.networking.x-k8s.io/v1alpha2`, like the exam template.
  Upstream has since moved it to `llm-d.ai`.
- Q10 picks the receiver of the code at random on every `up`.
