# Ansible: Canonical Kubernetes + Argo CD (Helm) + GitHub access

Single-node setup (Canonical Kubernetes). Playbooks run from your PC (inside **WSL/Ubuntu** - Ansible does not run natively on Windows)
and configure the EC2 server created by Terraform.

| File | What it does |
|---|---|
| `playbooks/01-kubernetes.yml` | Installs Canonical Kubernetes (snap `k8s`), bootstraps it, installs kubectl + Helm |
| `playbooks/02-argocd.yml` | Installs Argo CD with Helm (`argo/argo-cd`) |
| `playbooks/03-github-repo.yml` | Creates the Argo CD repository Secret (HTTPS token or SSH deploy key) |
| `playbooks/04-deploy-app.yml` | Creates an Argo CD Application that deploys the Helm chart (`app/`) from your GitHub repo |
| `site.yml` | Runs all four in order |

## Requirements
- One server (Terraform creates it): Ubuntu 24.04, **2 vCPU and 8 GB RAM recommended** (4 GB minimum), 30 GB disk
- Your PC (WSL): `sudo apt update && sudo apt install -y ansible`

## Steps
1. Copy your SSH private key into WSL and lock it down:
   ```bash
   mkdir -p ~/.ssh
   cp /mnt/c/Users/acer/terraform-project/terraform-aws-key ~/.ssh/terraform-aws-key
   chmod 600 ~/.ssh/terraform-aws-key
   ```
2. Edit `inventory.ini`: paste the output of `terraform output -raw ansible_inventory` (one public IP).
3. Edit `group_vars/all.yml`: set `github_repo_url` and `github_username`.
4. Test the connection:  `ansible k8s -m ping`
5. Run everything:      `ansible-playbook site.yml`
   (or one at a time: `ansible-playbook playbooks/01-kubernetes.yml`)
   You are asked for the GitHub token in step 3; it is not saved anywhere.

## GitHub access
- **HTTPS (default):** create a fine-grained Personal Access Token with read-only
  *Contents* access to the repo. Enter it when prompted.
- **SSH:** set `github_auth_method: ssh`, use a `git@github.com:USER/REPO.git` URL,
  create a key (`ssh-keygen -t ed25519 -f ~/.ssh/argocd-deploy-key`) and add the `.pub`
  as a read-only **Deploy key** in the repo's Settings.

## Open the Argo CD UI
Playbook 02 prints the admin password. Then:
```bash
ssh -i ~/.ssh/terraform-aws-key -L 8080:localhost:8080 ubuntu@EC2_IP
# on the server:
kubectl -n argocd port-forward svc/argocd-server 8080:443
```
Open https://localhost:8080 (accept the certificate warning), user `admin`.
Check **Settings > Repositories** to see your GitHub repo connected.

## Notes
- All playbooks are safe to re-run.
- Never commit tokens or private keys.

## Deploying the message-app (playbook 04)
- Push your project to GitHub first. `app_chart_path` in `group_vars/all.yml` must be the folder
  that contains `Chart.yaml` (default `app`).
- The chart pulls the image named in `app/values.yaml` (`bishesna/message-app:0.1`). It must
  exist in a registry the server can reach (public Docker Hub works with no extra setup).
- Do NOT also apply the plain manifests in `k8s/`; they use the same names and NodePort.
- Open the app with an SSH tunnel (see the playbook output) - no security group change needed.
