# infra-repo

Infrastructure for the message-app GitOps platform:

- **Terraform** — AWS network and the EC2 server
- **Ansible** — Canonical Kubernetes, Argo CD, Git access and GitOps bootstrap
- **Helm charts** — the message-app and the monitoring stack (Prometheus, Grafana, Loki, Alloy)

Related repos:
[docker-app](https://github.com/Bishesna18/docker-app) (app code + CI/CD) ·
[gitops-repo](https://github.com/Bishesna18/gitops-repo) (what Argo CD deploys)

---

## Architecture

```mermaid
flowchart LR
    dev[Developer] -->|push develop / merge to main| app[docker-app]
    app -->|GitHub Actions| hub[(Docker Hub<br/>bishesna/message-app)]
    app -->|commit image tag| gitops[gitops-repo]
    infra[infra-repo<br/>Helm charts] --> argo
    gitops -->|watched by| argo[Argo CD]
    argo -->|deploys| k8s[(Canonical Kubernetes<br/>on EC2)]
    hub -->|image pull| k8s
    tf[Terraform] -->|creates| ec2[VPC + EC2]
    ans[Ansible] -->|installs K8s + Argo CD,<br/>creates root app| k8s
```

| Repo | Contains | Written by |
|---|---|---|
| docker-app | App code, Dockerfile, CI/CD workflow | You |
| **infra-repo** | Terraform, Ansible, Helm charts | You |
| gitops-repo | Argo CD Applications, per-environment values | You **and** CI (image tags) |

---

## Layout

```
terraform/
  provider.tf, variables.tf, main.tf, outputs.tf
  terraform-aws-key.pub          public SSH key uploaded to AWS (private key is never committed)
ansible-k8s-argocd/
  inventory.ini                  EC2 public DNS + SSH key path
  group_vars/all.yml             versions, GitHub credential prefix, gitops settings
  playbooks/
    01-kubernetes.yml            Canonical Kubernetes (1.35), kubectl, Helm
    02-argocd.yml                Argo CD (Helm chart 10.20.0)
    03-github-repo.yml           Argo CD credential for every repo under github.com/Bishesna18
    04-bootstrap-gitops.yml      monitoring namespace, Grafana Secret, root Application
  templates/                     Jinja2 templates used by the playbooks
helm/
  app/                           message-app: Deployment, Service, Ingress, HPA, PDB,
                                 MySQL StatefulSet + Services + Secret
  kube-prometheus-stack/         Prometheus, Grafana, Alertmanager, exporters (chart 94.3.0)
  loki/                          Loki, single-binary mode (chart 7.7.0)
  alloy/                         Grafana Alloy DaemonSet + config (chart 1.16.0)
```

---

## Prerequisites

- AWS account and AWS CLI configured (`aws configure`). Free plan: `m7i-flex.large` in `ap-southeast-2`.
- Terraform ≥ 1.5
- Ansible with **ansible-core ≥ 2.16** (older versions fail on Ubuntu 24.04 with a `six.moves` error).
  Install with `pipx install --include-deps ansible`.
- A GitHub fine-grained token, **read-only (Contents)**, for `infra-repo` and `gitops-repo` (used by Argo CD).

---

## Setup

### 1. Create the server (Terraform)

```bash
cd terraform
ssh-keygen -t ed25519 -f terraform-aws-key        # only once; keep the private key secret
terraform init
terraform plan  -var="ssh_allowed_cidr=$(curl -s https://checkip.amazonaws.com)/32"
terraform apply -var="ssh_allowed_cidr=$(curl -s https://checkip.amazonaws.com)/32"
```

Creates a VPC, public subnet, internet gateway, route table, a security group allowing SSH
from your IP only, a key pair and an Ubuntu 24.04 EC2 instance.

> The EC2 resource ignores changes to `ami` and `associate_public_ip_address`, so later
> plans never replace the running server. **Always read the plan: it must say `0 to destroy`.**

### 2. Connect Ansible

```bash
cp terraform/terraform-aws-key ~/.ssh/terraform-aws-key && chmod 600 ~/.ssh/terraform-aws-key
```
Put the instance's **Public IPv4 DNS** in `ansible-k8s-argocd/inventory.ini`:
```ini
[k8s]
server ansible_host=<public-dns> ansible_user=ubuntu ansible_ssh_private_key_file=~/.ssh/terraform-aws-key
```
```bash
cd ansible-k8s-argocd
ansible k8s -m ping            # expect "pong"
```

### 3. Install and bootstrap

```bash
ansible-playbook playbooks/01-kubernetes.yml
ansible-playbook playbooks/02-argocd.yml             # prints the Argo CD admin password
ansible-playbook playbooks/03-github-repo.yml        # prompts for the read-only GitHub token
ansible-playbook playbooks/04-bootstrap-gitops.yml   # prompts for a Grafana admin password
```
Or all at once: `ansible-playbook site.yml`.

All playbooks are safe to run again.

### 4. Check

On the server:
```bash
kubectl -n argocd get applications      # 7 apps, all Synced / Healthy
kubectl get pods -A | grep -v -E "Running|Completed"
kubectl top nodes
```

---

## How Argo CD deploys everything

Ansible creates a single Application, **root**. Everything else is defined in Git.

```
root                          → gitops-repo/apps/
├── message-app-staging       → infra-repo/helm/app + gitops-repo/envs/staging/values.yaml
├── message-app-prod          → infra-repo/helm/app + gitops-repo/envs/prod/values.yaml
└── monitoring                → gitops-repo/monitoring/
    ├── kube-prometheus-stack → infra-repo/helm/kube-prometheus-stack
    ├── loki                  → infra-repo/helm/loki
    └── alloy                 → infra-repo/helm/alloy
```

- `root` and `monitoring` only create other Applications; the other five run Helm charts.
- All use automated sync with `prune` and `selfHeal`: Git is the source of truth.
- Don't `kubectl apply` / `helm install` these by hand — Argo CD reverts it.

### Environments (one cluster, separate namespaces)

| | Staging | Production |
|---|---|---|
| docker-app branch | `develop` | `main` |
| Namespace | `message-app-staging` | `message-app-prod` |
| Replicas | 1 | 2 |
| PDB | off | on |
| NodePort | 30005 | 30004 |
| MySQL storage | 1Gi | 2Gi |

---

## Monitoring

| Component | Role |
|---|---|
| Prometheus | Metrics (2-day retention); receives remote-write from Alloy |
| Grafana | Dashboards; Prometheus + Loki data sources; admin password from the `grafana-admin` Secret |
| Alertmanager | Alerts |
| node-exporter, kube-state-metrics | Node and Kubernetes object metrics |
| Loki | Logs (single binary, filesystem storage) |
| Grafana Alloy | DaemonSet collecting logs and metrics |

Alloy collects:
- **pod stdout/stderr logs** from `/var/log/pods` → Loki
- **node log files** (`/var/log/syslog`) → Loki
- **metrics** from pods annotated `prometheus.io/scrape: "true"` → Prometheus

The app chart adds those annotations when `monitoring.metrics.enabled: true` is set in the
environment's values file.

Example queries:
- Loki: `{namespace="message-app-prod"}`
- Prometheus: `sum by (status) (rate(flask_http_request_total[5m]))`

To change monitoring settings, edit `helm/<chart>/values.yaml` and push.

---

## Accessing the services

Only SSH (port 22, from your IP) is open. Use SSH tunnels:

| Service | On your laptop | On the server | Browser |
|---|---|---|---|
| Argo CD | `ssh -i ~/.ssh/terraform-aws-key -L 8080:localhost:8080 ubuntu@<dns>` | `kubectl -n argocd port-forward svc/argocd-server 8080:443` | https://localhost:8080 |
| Grafana | `ssh -i ~/.ssh/terraform-aws-key -L 3000:localhost:3000 ubuntu@<dns>` | `kubectl -n monitoring port-forward svc/kube-prometheus-stack-grafana 3000:80` | http://localhost:3000 |
| App (prod) | `ssh -i ~/.ssh/terraform-aws-key -L 7000:localhost:7000 ubuntu@<dns>` | `kubectl -n message-app-prod port-forward svc/message-app 7000:80` | http://localhost:7000 |

Argo CD admin password:
`kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d`

---

## Operations

### After stopping and starting the EC2 instance
The public IP and DNS change. Update `inventory.ini`. To refresh Terraform's outputs:
```bash
terraform apply -refresh-only -var="ssh_allowed_cidr=$(curl -s https://checkip.amazonaws.com)/32"
terraform output ec2_public_ip
```

### When SSH times out
Your own public IP probably changed. Update the security group (in place; the server is untouched):
```bash
cd terraform
terraform apply -var="ssh_allowed_cidr=$(curl -s https://checkip.amazonaws.com)/32"
```
The plan must show only `aws_security_group.ec2` changing and `0 to destroy`.

### Tearing down
```bash
cd terraform
terraform destroy -var="ssh_allowed_cidr=$(curl -s https://checkip.amazonaws.com)/32"
```
Run Terraform only from the machine that holds `terraform.tfstate` (it is not in Git).

---

## Troubleshooting

| Symptom | Fix |
|---|---|
| `terraform plan` shows the EC2 `must be replaced` | **Do not apply.** Check `lifecycle.ignore_changes` on `aws_instance.server` |
| SSH / Ansible `Connection timed out` | Instance stopped, old DNS in `inventory.ini`, or your IP changed (see above) |
| Ansible `No module named 'ansible.module_utils.six.moves'` | Upgrade to ansible-core ≥ 2.16 |
| Argo CD "repository not found" | Token can't read the repo → rerun playbook 03 |
| App `OutOfSync` / `Degraded` | `kubectl -n argocd describe application <name> \| sed -n '/Conditions/,$p'` |
| Pods `Pending` / `OOMKilled` | 8 GB node is full → `kubectl top pods -A --sort-by=memory` |
| Grafana `CreateContainerConfigError` | `grafana-admin` Secret missing → rerun playbook 04 |

---

## Security notes

- No tokens or passwords in Git: GitHub tokens are prompted at runtime, Grafana's password is a
  Secret created by Ansible, Terraform state and private keys are git-ignored.
- SSH allowed from one IP; all UIs are reached through SSH tunnels.
- Argo CD uses a read-only token; CI uses a separate token with write access to `gitops-repo` only.
- Known gap: the MySQL root password is a default in `helm/app/values.yaml` — move it to an
  existing Secret (or Sealed Secrets) before real use.
