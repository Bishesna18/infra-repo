# Beginner Terraform + AWS project (Windows)

This project creates a small AWS network and one Ubuntu EC2 instance. It does **not** create ECR or any container registry.

## What gets created

- 1 VPC
- 1 public subnet
- 1 internet gateway
- 1 route table and subnet association
- 1 security group (SSH allowed only from the IP address you provide)
- 1 EC2 key pair (AWS receives only your public key)
- 1 Ubuntu 24.04 LTS EC2 instance

> **Cost warning:** EC2, public IPv4 addresses, and other AWS resources can cost money. Check your AWS pricing and Free Tier eligibility before applying. Run `terraform destroy` when finished.

## Part 1 — Install the tools on Windows

Open **Windows PowerShell**.

### 1. Install Terraform CLI

If `winget` is available, run:

```powershell
winget install Hashicorp.Terraform
```

### 2. Install AWS CLI

```powershell
winget install Amazon.AWSCLI
```

Close PowerShell, open a new PowerShell window, and check both installations:

```powershell
terraform -version
aws --version
```

If Windows says a command is not recognized, reopen the terminal (or sign out and back in) so the updated PATH is loaded.

## Part 2 — Configure AWS CLI credentials

You need an AWS account and an IAM identity with permission to create the resources in this project. For learning, use an IAM user/role with only the permissions needed; do not use your AWS root access keys.

Run:

```powershell
aws configure
```

Enter the Access Key ID and Secret Access Key provided for your IAM identity. For the default region enter:

```text
ap-south-1
```

For output format enter:

```text
json
```

Check that the credentials work:

```powershell
aws sts get-caller-identity
```

This should return your AWS account and identity details. Never share your access keys or commit them to Git.

## Part 3 — Prepare the project

1. Extract this ZIP file.
2. Open PowerShell in the extracted `terraform-aws-beginner` folder.
3. Create an SSH key pair in this folder:

```powershell
ssh-keygen -t ed25519 -f terraform-aws-key
```

When asked for a passphrase, you can set one or press Enter twice to leave it empty. This creates:
- `terraform-aws-key` — private key. Keep it secret.
- `terraform-aws-key.pub` — public key. Terraform uploads this public key to AWS.

Do not upload or share the private key.

## Part 4 — Set your SSH source IP

Find your current public IPv4 address using a trusted IP-check service, then add `/32` to it.

For example, if the address is `203.0.113.10`, the value is:

```text
203.0.113.10/32
```

Use your real public IP, not the example address. This limits SSH access to your connection. If your public IP changes, update the value and apply again.

## Part 5 — Create the infrastructure

Run these commands in the project folder, in order:

```powershell
terraform init
terraform fmt
terraform validate
terraform plan -var="ssh_allowed_cidr=YOUR_PUBLIC_IP/32"
```

Replace `YOUR_PUBLIC_IP/32` with your actual IP and `/32`, for example:

```powershell
terraform plan -var="ssh_allowed_cidr=203.0.113.10/32"
```

If the plan looks correct, create the resources:

```powershell
terraform apply -var="ssh_allowed_cidr=203.0.113.10/32"
```

Replace the example IP with your own. Terraform asks for confirmation; type `yes` only after reviewing the plan.

Terraform prints the EC2 public IP and an SSH command at the end.

## Part 6 — Connect to EC2

From the same project folder, run the SSH command printed by Terraform. It looks like:

```powershell
ssh -i terraform-aws-key ubuntu@EC2_PUBLIC_IP
```

Replace `EC2_PUBLIC_IP` with the output value.

If SSH cannot connect, check that your current public IP still matches `ssh_allowed_cidr`, and that the instance has finished starting.

## Part 7 — Delete resources when finished

To avoid ongoing charges, run:

```powershell
terraform destroy -var="ssh_allowed_cidr=203.0.113.10/32"
```

Use the same real IP value you used for apply. Review the plan and type `yes` to confirm.

## Important notes

- No ECR is created in this project. We can add it later.
- The example uses `ap-south-1` (Mumbai) and `t2.micro`. Availability and pricing depend on your AWS account and region. Change `aws_region` or `instance_type` in `variables.tf` if needed.
- The Ubuntu AMI is looked up automatically for the selected region.
- Keep `terraform.tfstate`, your private SSH key, and AWS credentials private.
- If you change the SSH source IP, use the updated value for later `plan`, `apply`, or `destroy` commands.
