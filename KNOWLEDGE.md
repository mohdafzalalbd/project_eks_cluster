# KNOWLEDGE.md — AWS Jump Server + Amazon EKS DevOps Learning Lab

> **Purpose:** This is the deep-learning companion to `README.md`. README is the quick-start/deployment guide; this file explains the architecture, directory structure, Terraform/Ansible/shell code, commands, decisions, failures, troubleshooting, and production alternatives from the first step through the current working EKS lab.
>
> **Language:** English technical terms + Hinglish explanation.
>
> **Confidentiality:** This document intentionally uses placeholders. It does not contain personal AWS account IDs, real resource IDs, public/private IP addresses, private S3 bucket names, credentials, tokens, local usernames, or personal email addresses. Never paste `.env`, `terraform.tfvars`, backend state details, credentials, or unredacted command output into public GitHub.

---

## 0. How to use this knowledge file

Study one stage at a time. For each code file, use this sequence:

1. **Purpose** — file kis problem ko solve karti hai?
2. **Inputs** — values kahan se aati hain?
3. **Execution flow** — Terraform, shell, or Ansible ka order kya hai?
4. **Code breakdown** — each meaningful block/line ka role.
5. **Validation** — kaise prove karein ki kaam hua?
6. **Failure mode** — kya fail ho sakta hai?
7. **Production recommendation** — real environment mein kya improve karna hai?

The repository is the source of truth for exact code. This guide explains the code structure inspected in the public repositories. If a file changes later, compare this guide with the current source before following old commands.

### Repository links

- Repository 01 — Jump Server Automation: https://github.com/mohdafzalalbd/aws-devops-jump-server-automation
- Repository 02 — EKS Cluster: https://github.com/mohdafzalalbd/project_eks_cluster

---

# STAGE 1 — Understand the complete architecture

## 1.1 What are we building?

We split the lab into two independent repositories and two independent Terraform states.

### Repository 01 — Foundation / Jump Server

Creates the foundational AWS environment:

- VPC
- Public subnet
- Internet Gateway
- Public route table and default internet route
- Jump Server security group
- EC2 Jump Server
- IAM role, instance profile, and SSM permissions

The Jump Server is administered through AWS Systems Manager Session Manager (SSM). This design does not require inbound SSH or a PEM key.

### Repository 02 — EKS platform

Reuses the VPC and public subnet created by Repository 01. It creates:

- Two private subnets in separate Availability Zones
- Elastic IP and one NAT Gateway
- Private route table and associations
- EKS cluster and cluster IAM role
- EKS managed Spot node group and worker IAM role
- OIDC provider
- EKS managed add-ons
- EBS CSI driver IAM integration
- EKS cluster security-group ingress from the Jump Server security group on TCP 443

**Ownership is critical:** Repository 02 reads the existing VPC/public subnet/Internet Gateway; it does not own them. Never use one Terraform state for both repositories.

## 1.2 Architecture diagram

```mermaid
flowchart TB
    W["Workstation / WSL"]
    R1["Repo 01: Jump Server Automation"]
    R2["Repo 02: EKS Terraform"]
    VPC["Existing VPC"]
    PUB["Existing public subnet"]
    JS["EC2 Jump Server"]
    IGW["Internet Gateway"]
    NAT["NAT Gateway + EIP"]
    P1["Private subnet AZ-1"]
    P2["Private subnet AZ-2"]
    EKS["AWS-managed EKS control plane"]
    NODES["Managed EC2 worker nodes"]
    W --> R1
    R1 --> VPC
    W -->|"SSM Session Manager"| JS
    JS -->|"clone / execute"| R2
    R2 -->|"read existing network"| VPC
    VPC --> PUB
    PUB --> IGW
    PUB --> NAT
    NAT --> P1
    NAT --> P2
    P1 --> NODES
    P2 --> NODES
    JS -->|"HTTPS TCP 443"| EKS
    EKS --> NODES
```

## 1.3 Traffic flows

### Administration flow

Workstation → AWS API/SSM → SSM-managed EC2 agent → Jump Server shell.

SSM session connectivity is not the same as SSH connectivity. The local workstation needs AWS CLI and Session Manager plugin; the EC2 instance needs a suitable IAM instance role and SSM agent/network connectivity.

### EKS API flow

On the Jump Server:

`kubectl` → kubeconfig exec authentication using AWS CLI → EKS API endpoint → EKS control plane.

For the private endpoint path, DNS must resolve and network routing/security groups must allow HTTPS TCP 443. IAM authentication alone does not solve a network timeout.

### Worker outbound flow

Private worker node → private route table → NAT Gateway → public subnet → Internet Gateway → external package/image endpoints.

A NAT Gateway provides outbound connectivity; it does not make private nodes directly reachable from the internet.

## 1.4 Lab trade-offs vs production

| Lab design | Why used | Production consideration |
|---|---|---|
| One NAT Gateway for two AZs | Reduce hourly and data-processing cost | Consider one NAT per AZ for AZ fault isolation; compare cost |
| Spot worker nodes | Lower compute cost | Use diversified instance types, interruption handling, and On-Demand baseline for critical workloads |
| Public and private EKS API endpoints enabled | Flexible learning access | Restrict public CIDRs tightly or use private-only access with controlled connectivity |
| EKS control-plane logs disabled by default | Avoid extra log charges | Enable required audit/authenticator/api/controller/scheduler logs and retention |
| Small worker count | Learning environment | Size for requests, limits, disruption budgets, and capacity headroom |
| Single VPC lab | Learn core networking | Consider centralized network, segmentation, egress controls, and multi-account patterns |

---

# STAGE 2 — Repository 01: Jump Server Automation

## 2.1 Repository 01 directory structure

```text
aws-devops-jump-server-automation/
├── .env.example
├── .gitignore
├── LICENSE
├── README.md
├── scripts/
│   ├── setup.sh
│   ├── rebuild-jump-server.sh
│   └── lib/
│       └── config.sh
├── terraform/
│   └── aws-lab/
│       ├── environments/
│       │   └── jump-server/
│       │       └── dev/
│       │           ├── main.tf
│       │           ├── local.tf
│       │           ├── providers.tf
│       │           ├── versions.tf
│       │           ├── variables.tf
│       │           ├── outputs.tf
│       │           └── terraform.tfvars.example
│       └── modules/
│           ├── network/
│           │   ├── main.tf
│           │   ├── variables.tf
│           │   └── outputs.tf
│           ├── iam-ssm/
│           │   ├── main.tf
│           │   ├── variables.tf
│           │   └── outputs.tf
│           └── jump-server/
│               ├── main.tf
│               ├── variables.tf
│               └── outputs.tf
└── ansible/
    ├── ansible.cfg
    ├── requirements.txt
    ├── requirements.yml
    ├── inventory/
    │   ├── jump-server.aws_ec2.yml
    │   ├── jump-server.ini
    │   └── group_vars/
    │       └── jump_servers.yml
    ├── playbooks/
    │   ├── site.yml
    │   ├── common.yml
    │   ├── aws-cli.yml
    │   ├── terraform.yml
    │   ├── docker.yml
    │   ├── kubectl.yml
    │   ├── helm.yml
    │   ├── eksctl.yml
    │   └── connectivity.yml
    └── roles/
        ├── common/tasks/main.yml
        ├── aws_cli/tasks/main.yml
        ├── terraform/tasks/main.yml
        ├── docker/tasks/main.yml
        ├── kubectl/tasks/main.yml
        ├── helm/tasks/main.yml
        └── eksctl/
            ├── defaults/main.yml
            ├── files/eksctl_checksums.txt
            └── tasks/main.yml
```

### Directory purpose

| Path | Responsibility |
|---|---|
| `.env.example` | Safe template for local shell configuration; copy to ignored `.env` |
| `scripts/setup.sh` | First-time controller setup: Python venv, Ansible dependencies, local config files |
| `scripts/rebuild-jump-server.sh` | Orchestrates validation, Terraform plan/approval/apply, SSM wait, Ansible run |
| `scripts/lib/config.sh` | Parses and validates `.env`, exports configuration variables |
| `terraform/.../environments/.../dev` | Root Terraform module for this specific Jump Server environment |
| `terraform/.../modules/network` | Reusable VPC/public subnet/IGW/route resources |
| `terraform/.../modules/iam-ssm` | EC2 trust role, SSM managed policy, instance profile |
| `terraform/.../modules/jump-server` | Ubuntu AMI lookup, security group, EC2 instance |
| `ansible/inventory` | Dynamic/static host discovery and group variables |
| `ansible/playbooks` | High-level configuration workflows |
| `ansible/roles` | Reusable, task-focused configuration units |

## 2.2 Why root module and child modules?

Terraform root module = environment composition layer. It calls child modules and passes inputs.

Child modules = reusable building blocks.

Example:

```hcl
module "network" {
  source = "../../../modules/network"
  project_name = var.project_name
  environment = var.environment
  vpc_cidr = var.vpc_cidr
  public_subnet_cidr = var.public_subnet_cidr
  availability_zone = local.selected_availability_zone
  common_tags = local.common_tags
}
```

Line/block breakdown:

- `module "network"`: instantiate a module with local label `network`.
- `source`: relative path to the reusable module.
- `var.*`: values supplied to the root module.
- `local.*`: derived values computed in `local.tf`.
- Module outputs are exposed as `module.network.vpc_id`, etc.

This pattern avoids a giant single Terraform file and lets teams reuse modules across environments.

## 2.3 Root Terraform files

### `versions.tf`

Declares Terraform and provider compatibility:

```hcl
terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}
```

- `required_version`: Terraform CLI compatibility constraint.
- `required_providers`: provider source and version constraint.
- `~> 6.0`: permits compatible 6.x versions, not arbitrary major upgrades.
- `.terraform.lock.hcl`: records the selected provider build/checksums; commit it for reproducibility.

### `providers.tf`

```hcl
provider "aws" {
  region  = var.aws_region
  profile = var.aws_profile
  default_tags {
    tags = {
      Project     = var.project_name
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}
```

- Provider config tells Terraform which AWS region/profile to use.
- `default_tags` applies common tags to supported AWS resources.
- A profile is useful on a workstation. On EC2, prefer an attached IAM role/credential chain instead of copying long-lived keys.

### `variables.tf`

Variables define the module's input contract: region, profile, project/environment, EC2 type, root volume size, VPC/subnet CIDRs, AZ, owner, and AMI architecture.

Validation block example:

```hcl
validation {
  condition     = contains(["amd64", "arm64"], var.ami_architecture)
  error_message = "AMI architecture must be either amd64 or arm64."
}
```

Terraform rejects unsupported input before resource creation. This is input validation, not an AWS runtime health check.

### `local.tf`

```hcl
locals {
  jump_server_name = "${var.project_name}-${var.environment}-jump-server"
  selected_availability_zone = var.availability_zone != null ? var.availability_zone : data.aws_availability_zones.available.names[0]
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    Owner       = var.owner_name
    ManagedBy   = "Terraform"
  }
}
```

- `locals`: computed/reusable expressions.
- String interpolation builds a consistent EC2 Name tag.
- Conditional expression uses explicitly selected AZ, otherwise first available AZ.
- `common_tags` prevents repeated tag blocks.

Production note: selecting `names[0]` is deterministic only relative to the provider's returned ordering, not necessarily a deliberate AZ strategy. For production, explicitly choose approved AZs and validate capacity/resilience.

### `main.tf`

- `data.aws_caller_identity.current`: reads the account identity used by the provider.
- `data.aws_availability_zones.available`: discovers available AZs.
- `module.network`: creates VPC/network foundation.
- `module.iam_ssm`: creates EC2 SSM role/profile.
- `module.jump_server`: creates EC2 and security group.
- `module.*.output`: wires resources between modules without hardcoding generated IDs.

### `outputs.tf`

Outputs expose useful values after apply:

- Account ID and Region
- Jump Server name
- VPC and public subnet IDs
- Internet Gateway and route table IDs
- EC2 instance ID/public/private IP
- Jump Server security group ID
- AMI ID and IAM role name

Use `terraform output -raw <name>` for one scalar output. Treat account IDs and public IPs as private operational information; don't publish them in a public knowledge file.

## 2.4 Network module

### `modules/network/main.tf`

Resource flow:

1. `aws_vpc.main`: creates VPC using `var.vpc_cidr`; enables DNS support/hostnames.
2. `aws_subnet.public`: creates public subnet inside that VPC; `map_public_ip_on_launch = true`.
3. `aws_internet_gateway.main`: attaches IGW to VPC.
4. `aws_route_table.public`: creates route table.
5. `aws_route.public_internet`: default route `0.0.0.0/0` to IGW.
6. `aws_route_table_association.public`: associates route table to subnet.

Important: A subnet is not public merely because it is named "public". It is public because its effective route table has a route to an Internet Gateway and instances have a public IPv4/EIP path where needed.

Production additions:
- At least two public subnets across AZs for resilient public load balancers/NAT design.
- Explicit NACL/SG design, VPC Flow Logs, IPAM/CIDR governance.
- Avoid assuming every workload should have a public IP.

## 2.5 IAM/SSM module

### `modules/iam-ssm/main.tf`

```hcl
resource "aws_iam_role" "ec2_ssm" {
  name = "${var.project_name}-${var.environment}-ec2-ssm-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = { Service = "ec2.amazonaws.com" }
      Action = "sts:AssumeRole"
    }]
  })
}
```

- IAM role is an identity EC2 can assume.
- Trust policy says `ec2.amazonaws.com` is the trusted service.
- `sts:AssumeRole` is the role-assumption action.

Then:

- `aws_iam_role_policy_attachment`: attaches AWS managed `AmazonSSMManagedInstanceCore`.
- `aws_iam_instance_profile`: wraps the role for attachment to EC2.
- Instance profile is attached in `aws_instance.iam_instance_profile`.

Do not confuse:
- **Trust policy**: who can assume the role?
- **Permissions policy**: what can the assumed role do?

`AmazonSSMManagedInstanceCore` enables core SSM managed-node communication; it does not grant EKS provisioning permissions.

Production: scope additional permissions tightly; use approved access workflows, session logging, patching, and least privilege.

## 2.6 Jump Server module

### `modules/jump-server/main.tf`

Important blocks:

- `data.aws_ami.ubuntu`: finds latest matching official Ubuntu 24.04 AMI.
- `owners = ["099720109477"]`: restricts AMI owner to Canonical's publisher account.
- AMI filters select name, CPU architecture, HVM virtualization, and EBS root device.
- `data.aws_ec2_instance_type.selected`: discovers supported architectures for selected instance type.
- `aws_security_group.jump_server`: creates SG with no ingress rule and outbound egress.
- `aws_instance.jump_server`: creates EC2 with AMI, instance type, subnet, SG, IAM profile.
- `associate_public_ip_address = true`: gives the Jump Server public egress path in this lab.
- `root_block_device`: gp3, encrypted, delete on termination.
- `metadata_options.http_tokens = "required"`: requires IMDSv2.
- `lifecycle.precondition`: blocks an AMI/instance architecture mismatch.

**No ingress rule:** This is intentional. SSM is the access method, not SSH port 22.

Production considerations:
- Prefer private subnet + VPC endpoints for SSM (ssm, ssmmessages, ec2messages where applicable) or controlled egress, rather than public IP.
- Consider no persistent bastion at all if Session Manager/EC2 Instance Connect Endpoint/centralized access patterns fit.
- Restrict egress rather than unrestricted `0.0.0.0/0` when feasible.
- Use hardened AMI, patching, EDR, session logging, and short-lived access.

---

# STAGE 3 — Repository 01 shell automation and Ansible

## 3.1 `scripts/setup.sh` — first-time controller setup

This script runs on the **workstation/controller**, not on the EC2 Jump Server.

What it does:
1. Enables strict Bash error handling (`set -Eeuo pipefail`).
2. Resolves repository paths independent of current working directory.
3. Checks Python 3.11+ and required project files.
4. Creates `.env` and Terraform variables from example templates only if absent.
5. Preserves existing user config on reruns.
6. Creates isolated Python virtual environment at `ansible/.venv`.
7. Installs pinned Ansible Python packages.
8. Installs Ansible collections.
9. Verifies Ansible and pip dependency consistency.

It does **not** create AWS infrastructure.

Key Bash concepts:
- `set -e`: stop on unhandled command failure.
- `set -u`: fail on unset variable expansion.
- `set -o pipefail`: a pipeline fails if a command inside it fails.
- `SCRIPT_DIR`: directory containing this script.
- `BASH_SOURCE[0]`: current script path.
- `dirname`: parent directory.
- `PROJECT_ROOT`: repository root derived from script location.
- `[[ -f file ]]`: test regular file exists.
- `command -v tool`: check command availability.
- `python3 -m venv`: isolated Python environment.
- `source .../activate`: activates environment in current shell.
- `pip install -r`: installs pinned packages.
- `ansible-galaxy collection install -r`: installs required collections.

Commands:

```bash
chmod +x scripts/setup.sh
./scripts/setup.sh
source ansible/.venv/bin/activate
ansible --version
python -m pip check
```

Production recommendation:
- Pin package versions and verify hashes where practical.
- Use a lock/constraints strategy.
- Avoid installing unpinned "latest" packages in reproducible production pipelines.
- Keep local credentials/config separate from source control.

## 3.2 `scripts/lib/config.sh` — safe configuration loader

Purpose: parse `.env` as data, validate allowed keys/values, and export shell variables.

Important logic:
- Computes `PROJECT_ROOT` relative to script location.
- Fails if `.env` is missing.
- Uses an associative array `config`.
- Reads each line with `while IFS= read -r line`.
- Skips blank lines and comment lines.
- Validates `KEY=value` syntax with Bash regex.
- Uses `BASH_REMATCH` to extract key/value.
- `case` allows only approved keys.
- Trims whitespace and removes matching quotes.
- Exports defaults for profile, region, project, environment and name.
- Validates AWS region/name/bucket formats.
- Does not `source .env`; this is safer than executing arbitrary shell content from a config file.

Why not `source .env`? A sourced file is executable shell code. A parser that accepts only known `KEY=value` entries reduces accidental code execution risk.

Troubleshooting:
- `Invalid configuration line`: malformed line, spaces/quotes, or pasted non-KEY=value content.
- `Unsupported configuration key`: typo or key not in allowlist.
- `AWS_DEFAULT_REGION must match AWS_REGION`: region mismatch.
- S3 bucket error: bucket missing, placeholder still present, invalid name, wrong region or no access.

Useful checks (do not paste private values publicly):

```bash
grep -n '^[[:space:]]*[^#[:space:]].*' .env
bash -n scripts/lib/config.sh
```

## 3.3 `scripts/rebuild-jump-server.sh` — full deployment orchestrator

This is not merely an installer. It orchestrates Terraform and Ansible end-to-end.

### Execution order

1. Strict Bash mode.
2. Resolve paths.
3. Set retry limits for EC2 and SSM.
4. Register error trap.
5. Load/validate `.env`.
6. Export AWS profile.
7. Verify Terraform, AWS CLI and Session Manager plugin.
8. Activate Ansible virtual environment.
9. Verify AWS identity using STS.
10. Verify S3 transfer bucket owner/access/region.
11. `terraform init`.
12. Generate saved Terraform plan.
13. Display the plan.
14. Require explicit `DEPLOY` approval.
15. Apply the exact saved plan.
16. Poll EC2 until exactly one expected instance is running.
17. Poll SSM until instance is Online.
18. Validate dynamic inventory and group.
19. Test Ansible SSM connection with ping.
20. Run complete Ansible site playbook.
21. Print final status.

### Important commands used inside

```bash
aws sts get-caller-identity
```
Confirms which AWS identity is active. Always verify account/role before creating or deleting resources.

```bash
aws s3api head-bucket --bucket "$BUCKET" --expected-bucket-owner "$ACCOUNT"
```
Checks bucket exists/is accessible and owner matches expected account.

```bash
aws s3api get-bucket-location
```
Checks bucket Region. S3 represents `us-east-1` location as null/None in this API response, so the script normalizes it.

```bash
terraform init -input=false
```
Initializes backend and providers without interactive prompts.

```bash
umask 077
PLAN_FILE="$(mktemp ...)"
terraform plan -out="$PLAN_FILE"
terraform show -no-color "$PLAN_FILE"
terraform apply "$PLAN_FILE"
```

Why saved plan?
- Review exactly what Terraform intends to do.
- Apply the same saved plan after approval.
- Avoid generating a different plan between review and apply.
- `umask 077` limits access to temporary plan file; plans can contain sensitive values.
- Cleanup trap removes the temporary plan.

`read -r` obtains approval. Only exact `DEPLOY` continues.

Polling loops:
- EC2 state is checked repeatedly with AWS CLI.
- More than one matching instance is treated as unsafe/ambiguous.
- SSM status is polled until `Online`.
- `sleep` pauses between attempts.
- Retry count × interval determines maximum wait window.

`trap on_error ERR` reports line/exit code. `trap cleanup EXIT` removes temporary plan file.

Production improvement:
- Consider `terraform apply` from CI/CD with remote state, approvals and OIDC role assumption.
- Use explicit timeouts, structured logs, retries with backoff, and clear rollback/recovery runbooks.
- Do not auto-destroy infrastructure after Ansible failure; diagnose first.
- Protect plan files and state as sensitive artifacts.

## 3.4 Ansible fundamentals in this project

Ansible controller = workstation. Managed node = EC2 Jump Server. Connection = `amazon.aws.aws_ssm`, not SSH.

### `ansible/ansible.cfg`

- `inventory`: dynamic AWS EC2 inventory file.
- `roles_path`: where Ansible finds local roles.
- `interpreter_python`: automatic Python interpreter discovery.
- `retry_files_enabled = False`: avoids old retry file clutter.

### Dynamic inventory

`inventory/jump-server.aws_ec2.yml`:
- Uses `amazon.aws.aws_ec2` plugin.
- Selects configured AWS region.
- Filters instances by running state and tags (`Name`, `Project`, `Environment`).
- Uses Name tag as Ansible hostname.
- Composes SSM connection variables.
- Creates `jump_servers` group for matching instances.

The inventory discovers hosts dynamically; no static IP is required.

Useful commands:

```bash
source scripts/lib/config.sh
load_project_config
export AWS_DEFAULT_PROFILE="$AWS_PROFILE"
cd ansible
source .venv/bin/activate

ansible-inventory --graph
ansible-inventory --list
ansible jump_servers -m ansible.builtin.ping
```

`ping` is an Ansible connectivity test, not ICMP ping.

### `playbooks/site.yml`

```yaml
- name: Configure complete DevOps Jump Server
  hosts: jump_servers
  become: true
  gather_facts: true
  roles:
    - common
    - aws_cli
    - terraform
    - docker
    - kubectl
    - helm
    - eksctl
```

- `hosts`: target group.
- `become: true`: privilege escalation (sudo) for system package installation.
- `gather_facts`: collects OS/architecture details.
- `roles`: execute role tasks in order.

### Role purposes

| Role | Main responsibility |
|---|---|
| `common` | apt cache and common packages: Git, curl, wget, unzip, jq, certificates, GnuPG |
| `aws_cli` | detect architecture, download AWS CLI v2, install and verify |
| `terraform` | add HashiCorp signed apt repository, install Terraform, verify |
| `docker` | configure Docker apt key/repo, install Engine/CLI/containerd/buildx/Compose, enable service |
| `kubectl` | detect architecture, read stable Kubernetes release, download binary with SHA256 checksum |
| `helm` | verify repository signing key fingerprint, add apt repository, install Helm |
| `eksctl` | detect architecture, download release archive, verify checksum, install and verify |

### Idempotency

Ansible modules such as `apt`, `file`, `service`, `get_url`, `unarchive` and `copy` are designed to converge systems toward a desired state. `creates`, `when`, `state: present`, and `state: started` help avoid unnecessary changes.

Production note: pin exact versions instead of always tracking stable/latest. Verify upstream signing keys/checksums, maintain patch windows, and test role changes in a non-production environment.

### Run all or one role

```bash
ansible-playbook playbooks/site.yml
ansible-playbook playbooks/docker.yml
ansible-playbook playbooks/kubectl.yml
ansible-playbook playbooks/helm.yml
ansible-playbook playbooks/terraform.yml
ansible-playbook playbooks/eksctl.yml
ansible-playbook playbooks/site.yml --syntax-check
```

---

# STAGE 4 — Repository 02: EKS Cluster Terraform

## 4.1 Repository 02 directory structure

```text
project_eks_cluster/
├── .gitignore
├── .terraform.lock.hcl
├── README.md
├── main.tf
├── variables.tf
├── data.tf
├── networking.tf
├── eks.tf
├── node_groups.tf
├── addons.tf
├── security_groups.tf
├── outputs.tf
├── backend.hcl.example
├── terraform.tfvars.example
└── scripts/
    └── setup.sh
```

### Why these files are separate

| File | Responsibility |
|---|---|
| `main.tf` | Terraform version, provider requirements, S3 backend declaration, AWS provider |
| `variables.tf` | Inputs and validation rules |
| `data.tf` | Read existing VPC/subnet/IGW/AZ data; safety check |
| `networking.tf` | Private subnets, subnet tags, NAT/EIP, private route table/associations |
| `eks.tf` | EKS cluster IAM role, cluster, OIDC provider |
| `node_groups.tf` | Worker IAM role/policies and managed Spot node group |
| `addons.tf` | VPC CNI, CoreDNS, kube-proxy, EBS CSI add-on and IRSA role |
| `security_groups.tf` | Jump Server SG → EKS cluster SG ingress on TCP 443 |
| `outputs.tf` | Useful IDs, endpoint, version, OIDC and kubeconfig command |
| `backend.hcl.example` | Template for remote S3 state backend |
| `terraform.tfvars.example` | Template for account-specific variable inputs |
| `scripts/setup.sh` | Installs/checks local tools and optionally configures kubeconfig |

Terraform does not require one resource per file. All `.tf` files in a directory are loaded as one root module. Splitting files is for readability and ownership.

## 4.2 `main.tf` — Terraform/provider/backend

Key blocks:

- `required_version = ">= 1.10.0"`: minimum Terraform CLI version.
- AWS provider source/version: selects HashiCorp AWS provider.
- TLS provider: reads EKS OIDC issuer certificate fingerprint.
- `backend "s3" {}`: declares remote S3 backend; actual bucket/key/region are passed during `terraform init -backend-config=backend.hcl`.
- AWS provider `region = var.aws_region`.
- `default_tags`: common Project, Environment, Owner and ManagedBy tags.

Important: backend initialization happens before normal variable evaluation. Do not try to use `var.aws_region` inside the backend block; pass backend values through a backend config file.

## 4.3 `variables.tf` — input contract

Main inputs:

- Project/environment/owner naming and tags
- AWS Region
- Existing VPC ID and public subnet ID
- Private subnet CIDRs
- Two AZ names
- Cluster name and EKS Kubernetes version
- Public API endpoint allowed CIDRs
- Control plane log types
- Worker instance types, disk, min/max/desired counts
- Existing Jump Server security group ID

Validation examples:
- Regex ensures VPC ID starts with `vpc-`.
- Regex ensures subnet ID starts with `subnet-`.
- CIDR validation uses `cidrhost`.
- `length(...) > 0` prevents empty public allowlist.

`jump_server_security_group_id` was added after diagnosing EKS API TCP 443 connectivity. It tells Terraform which existing SG is allowed to reach the EKS cluster SG.

Production:
- Use variable validation for CIDRs, allowed versions, counts, and naming.
- Put sensitive values in an approved secret/config mechanism; avoid committing `.tfvars`.
- Use environment-specific tfvars files and remote state per environment.

## 4.4 `data.tf` — read-only references

- `data.aws_vpc.shared`: reads existing VPC by ID.
- `data.aws_subnet.public`: reads existing public subnet by ID.
- `data.aws_internet_gateway.existing`: finds IGW attached to the VPC.
- `data.aws_availability_zones.available`: lists available AZs.
- `check "public_subnet_vpc"`: asserts that the public subnet belongs to the configured VPC.

**Resource vs data source**
- `resource`: Terraform manages lifecycle of the object.
- `data`: Terraform reads an existing object; it does not create/destroy it.

This is how Repo 02 reuses Repo 01's network without claiming ownership of it.

## 4.5 `networking.tf` — private EKS networking

### Private subnets

Two `aws_subnet` resources:
- same existing VPC ID from data source.
- separate CIDR and AZ.
- `map_public_ip_on_launch = false`.
- tags identify internal load-balancer role and cluster ownership/discovery.

### Existing public subnet tags

`aws_ec2_tag` adds:
- `kubernetes.io/cluster/<cluster-name> = shared`
- `kubernetes.io/role/elb = 1`

These tags help Kubernetes/AWS load-balancer controllers discover suitable subnets. Terraform manages these specific tag keys, not the whole subnet.

### NAT Gateway and EIP

- `aws_eip.nat`: allocates Elastic IP in VPC domain.
- `aws_nat_gateway.main`: places NAT Gateway in existing public subnet and attaches EIP.
- `depends_on` existing IGW data reference ensures Terraform graph has dependency context.

### Private route table

- `aws_route_table.private`: belongs to existing VPC.
- `0.0.0.0/0` route points to NAT Gateway.
- Two `aws_route_table_association` resources attach both private subnets to this route table.

**One NAT shared by two AZs:** cost-conscious but not full AZ fault isolation. If NAT's AZ has a failure, private subnet outbound traffic from the other AZ may also be affected. Production commonly considers one NAT per AZ, or VPC endpoints to reduce NAT dependency/cost.

## 4.6 `eks.tf` — EKS control plane and OIDC

### Cluster IAM role

- `aws_iam_role.eks_cluster_role`: role for EKS service.
- Trust policy principal is `eks.amazonaws.com`.
- `aws_iam_role_policy_attachment`: attaches `AmazonEKSClusterPolicy`.

### EKS cluster resource

- `name`, `version`, `role_arn`.
- `enabled_cluster_log_types`: configured log categories.
- `vpc_config.subnet_ids`: the two private subnet IDs.
- `endpoint_public_access = true`: public endpoint enabled.
- `endpoint_private_access = true`: private endpoint enabled.
- `public_access_cidrs`: limits public API access.
- `access_config.authentication_mode = API_AND_CONFIG_MAP`.
- `bootstrap_cluster_creator_admin_permissions = true`: gives cluster creator admin bootstrap permissions.
- `depends_on`: IAM policy attachment and route table associations must exist first.

### OIDC provider

- EKS exposes OIDC issuer URL.
- `data.tls_certificate.eks` reads certificate chain/fingerprint.
- `aws_iam_openid_connect_provider.eks` registers issuer with IAM.
- `client_id_list = ["sts.amazonaws.com"]`.

OIDC enables IAM Roles for Service Accounts (IRSA), allowing a Kubernetes service account to obtain AWS role credentials without putting static AWS keys in a pod.

## 4.7 `node_groups.tf` — managed Spot worker nodes

Worker IAM role trust principal = `ec2.amazonaws.com`.

Policies attached:
- `AmazonEKSWorkerNodePolicy`: worker node control-plane interaction.
- `AmazonEKS_CNI_Policy`: VPC CNI networking permissions (policy placement is a design choice; production may move CNI permissions to a dedicated IRSA role).
- `AmazonEC2ContainerRegistryReadOnly`: pull images from ECR.
- `AmazonSSMManagedInstanceCore`: allows node SSM management if network/agent requirements are met.

`aws_eks_node_group.spot`:
- points to cluster name and worker IAM role.
- uses two private subnets.
- `capacity_type = "SPOT"`.
- instance types are a list for diversification.
- disk size controls worker root disk.
- scaling config controls min/max/desired node count.
- update config allows one unavailable node during updates.
- labels identify worker/spot nodes.
- dependencies ensure worker policies attach before node group creation.

Spot caveat: capacity can be interrupted. Production workloads need multiple instance types, topology spread, PDBs, graceful termination handling, and a reliable capacity baseline.

## 4.8 `addons.tf` — managed add-ons and EBS CSI

Managed add-ons:
- `vpc-cni`: pod networking/IP allocation.
- `coredns`: cluster DNS.
- `kube-proxy`: service networking rules.
- `aws-ebs-csi-driver`: provisions/attaches EBS volumes for PersistentVolumes.

The first three add-ons depend on node group in this implementation. This is a project-specific ordering choice; validate supported lifecycle requirements for your EKS version.

### EBS CSI IRSA role

Trust policy:
- Federated principal = EKS OIDC provider.
- `sts:AssumeRoleWithWebIdentity`.
- `aud` must be `sts.amazonaws.com`.
- `sub` is restricted to `system:serviceaccount:kube-system:ebs-csi-controller-sa`.

This restricts which service account can assume the role.

Then:
- attach `AmazonEBSCSIDriverPolicy`.
- set `service_account_role_arn` on EBS CSI add-on.
- dependency ensures policy is attached before add-on uses the role.

## 4.9 `security_groups.tf` — why it was added

```hcl
resource "aws_vpc_security_group_ingress_rule" "jump_to_eks_api" {
  security_group_id = aws_eks_cluster.main.vpc_config[0].cluster_security_group_id
  referenced_security_group_id = var.jump_server_security_group_id
  ip_protocol = "tcp"
  from_port   = 443
  to_port     = 443
}
```

Breakdown:
- Resource type creates a VPC security group ingress rule.
- Destination SG = EKS cluster security group.
- Source = existing Jump Server security group, referenced by SG ID rather than a hardcoded IP.
- Protocol TCP.
- Port range 443 only.

Why source SG instead of source IP?
- SG reference is identity-based network authorization within supported VPC connectivity conditions.
- It survives Jump Server private IP changes as long as the SG identity remains the same.
- It avoids broad CIDR access.

## 4.10 `outputs.tf`

Outputs expose:
- existing shared VPC ID
- private subnet IDs
- NAT Gateway ID/public IP
- cluster name, endpoint, version
- sensitive certificate authority data
- OIDC provider ARN
- worker node role ARN
- ready-to-copy `aws eks update-kubeconfig` command

Use `terraform output` to inspect. Avoid publishing endpoint/account/network metadata if repository is public and environment is private.

---

# STAGE 5 — Repo 02 `scripts/setup.sh`: tools vs infrastructure

This script is a **Jump Server tools bootstrap helper**, not the Terraform EKS provisioner.

It contains:
- strict mode and log color helpers.
- `apt-get update` and installs curl/unzip/wget/git/jq/bash-completion.
- AWS CLI v2 install only if `aws` is absent.
- kubectl install only if absent.
- kubeconfig function using `aws eks update-kubeconfig`.
- Helm install if absent.
- Terraform install if absent.
- kubectl Bash completion and `k` alias.
- version verification.

### Important behavior

The script executes top-to-bottom. The kubeconfig function is only invoked when first argument equals `kubeconfig`, but the rest of the script still runs afterward. Therefore:

```bash
./scripts/setup.sh
```

means install/check the toolchain; and

```bash
./scripts/setup.sh kubeconfig
```

means run the same toolchain steps and also execute kubeconfig setup when that section is reached.

### Why it was not required to create EKS

The script installs tools. Terraform configuration files create AWS resources. We manually ran:

```bash
terraform init
terraform fmt
terraform validate
terraform plan
terraform apply
```

That is a valid Terraform workflow. The script is optional environment preparation.

### Script limitations to understand

- It hardcodes the lab cluster name and Region in kubeconfig function.
- It pins a kubectl version in the script; ensure it is compatible with the cluster version.
- It pins an older Terraform version in its fallback install block; compare against the actual Terraform version constraint and current approved tool version.
- `echo ... >> ~/.bashrc` can append duplicate aliases/completion lines on repeated runs unless guarded.
- The `command -v` checks skip installation if a binary exists, but do not ensure the installed version is the desired version.
- `curl | bash` for Helm is convenient but production should pin version, verify provenance, and use controlled artifact sources.
- Running the script with `kubeconfig` still performs all other setup steps; it is not a kubeconfig-only command.

Production improvements:
- Accept `CLUSTER_NAME`, `AWS_REGION`, tool versions as validated environment variables/arguments.
- Make `.bashrc` modifications idempotent using grep guard or a managed config block.
- Check version compatibility rather than only binary existence.
- Pin tool versions and verify checksums/signatures.
- Separate `install-tools` and `configure-kubeconfig` subcommands.
- Add architecture detection for downloads.

---

# STAGE 6 — End-to-end deployment workflow

## 6.1 Workstation: deploy Repository 01

Clone:

```bash
git clone https://github.com/mohdafzalalbd/aws-devops-jump-server-automation.git
cd aws-devops-jump-server-automation
```

First-time setup:

```bash
./scripts/setup.sh
```

Configure private `.env` and Terraform tfvars using the examples. Create a private S3 transfer bucket for Ansible SSM transfer. Never reuse someone else's bucket.

Verify local identity and tools:

```bash
aws sts get-caller-identity
aws --version
terraform version
session-manager-plugin
```

Run orchestrator:

```bash
./scripts/rebuild-jump-server.sh
```

Read the Terraform plan. Type exact `DEPLOY` only after reviewing expected changes.

Verify outputs from the Terraform environment directory:

```bash
terraform output
terraform output -raw vpc_id
terraform output -raw public_subnet_id
terraform output -raw jump_server_instance_id
terraform output -raw jump_server_security_group_id
```

## 6.2 Connect to Jump Server

```bash
aws ssm start-session --target <JUMP_SERVER_INSTANCE_ID> --region <REGION>
```

Inside EC2:

```bash
hostname
cat /etc/os-release
uname -m
aws --version
terraform version
kubectl version --client
helm version
aws sts get-caller-identity
```

Do not assume the EC2 role grants permission to provision EKS. Verify the effective AWS identity and approved permissions.

## 6.3 Clone Repository 02 on Jump Server

```bash
mkdir -p ~/devops-projects
cd ~/devops-projects
git clone https://github.com/mohdafzalalbd/project_eks_cluster.git
cd project_eks_cluster
```

Inspect files:

```bash
pwd
find . -maxdepth 2 -type f -not -path './.git/*' | sort
```

## 6.4 Configure backend and variables

```bash
cp backend.hcl.example backend.hcl
cp terraform.tfvars.example terraform.tfvars
chmod 600 backend.hcl terraform.tfvars
```

Edit both with your own:
- S3 state bucket and key
- AWS Region
- existing VPC ID
- public subnet ID
- Jump Server SG ID
- unused private subnet CIDRs
- AZ names
- trusted public IP CIDR for public API access
- cluster and node settings

Use a dedicated S3 backend bucket with versioning, encryption, public access block, and state lockfile support. Keep backend bucket/key stable across runs.

**Never commit `backend.hcl`, `terraform.tfvars`, state files, `.env`, credentials, or private output.**

## 6.5 Terraform execution

```bash
terraform init -backend-config=backend.hcl
terraform fmt -recursive
terraform validate
terraform plan
```

Read the plan:
- `+` create
- `~` update in place
- `-/+` destroy and recreate
- `-` destroy

Only apply after reviewing:

```bash
terraform apply
```

For automation, a saved plan can be reviewed and applied:

```bash
terraform plan -out=tfplan
terraform show -no-color tfplan
terraform apply tfplan
rm -f tfplan
```

Treat plan files as sensitive.

## 6.6 Configure kubectl

```bash
aws eks update-kubeconfig \
  --name <CLUSTER_NAME> \
  --region <REGION>
```

Validate:

```bash
kubectl cluster-info
kubectl get nodes -o wide
kubectl get pods -A
kubectl get svc -A
```

If using the setup helper's hardcoded cluster/region, verify those values match your actual environment before invoking `./scripts/setup.sh kubeconfig`.

---

# STAGE 7 — Real incident: Jump Server could not reach EKS API

## 7.1 Symptom

`kubectl`/`aws eks update-kubeconfig` could configure client context, but API calls timed out. DNS resolved the private EKS endpoint, yet TCP connection to port 443 failed.

Key concept:
- kubeconfig creation is local configuration.
- AWS IAM authentication is identity authorization.
- TCP 443 connectivity is network reachability.
These are separate layers.

## 7.2 Layer-by-layer troubleshooting

### Layer 1 — Identity

```bash
aws sts get-caller-identity
```

Confirms current AWS identity/account.

### Layer 2 — EKS cluster config

```bash
aws eks describe-cluster \
  --name <CLUSTER_NAME> \
  --region <REGION> \
  --query 'cluster.resourcesVpcConfig'
```

Inspect:
- endpoint public/private flags
- cluster security group
- subnet IDs
- public access CIDRs

### Layer 3 — DNS

```bash
nslookup <EKS_API_HOSTNAME>
```

or:

```bash
getent hosts <EKS_API_HOSTNAME>
```

DNS resolution proves hostname lookup only. It does not prove TCP connectivity.

### Layer 4 — TCP 443

```bash
nc -vz -w 5 <RESOLVED_PRIVATE_IP> 443
```

- success = TCP handshake established.
- timeout = packets likely dropped/route/SG/NACL path issue.
- refused = host/path reachable but listener rejected (less typical for managed EKS endpoint).

### Layer 5 — Security groups

Inspect EKS cluster SG and Jump Server SG:

```bash
aws ec2 describe-security-groups \
  --group-ids <EKS_CLUSTER_SG_ID> <JUMP_SERVER_SG_ID> \
  --region <REGION>
```

Required flow: EKS cluster SG ingress must allow TCP 443 from Jump Server SG.

### Fix applied

An ingress rule was created in AWS allowing TCP 443 from the Jump Server security group to the EKS cluster security group.

The rule was initially created manually to restore connectivity. The Terraform resource was then added in `security_groups.tf`, and the variable was added to `variables.tf`.

### Manual rule example — learning/debug only

```bash
aws ec2 authorize-security-group-ingress \
  --group-id <EKS_CLUSTER_SG_ID> \
  --protocol tcp \
  --port 443 \
  --source-group <JUMP_SERVER_SG_ID> \
  --region <REGION>
```

If it already exists, AWS can return an authorization duplicate error. Inspect first; don't blindly repeat.

## 7.3 Second issue: AWS rule existed but Terraform did not own it

After adding Terraform resource code, `terraform plan` could propose creating a duplicate because the AWS rule existed outside Terraform state.

This is the difference:
- Real infrastructure: rule exists in AWS.
- Terraform configuration: desired rule is described in `.tf`.
- Terraform state: Terraform's record linking resource address to real AWS object.

All three must be aligned.

### Import existing rule

```bash
terraform import \
  aws_vpc_security_group_ingress_rule.jump_to_eks_api \
  <SECURITY_GROUP_RULE_ID>
```

Then:

```bash
terraform plan
```

Expected after correct import and matching config:

```text
No changes. Your infrastructure matches the configuration.
```

Do not import blindly:
- Confirm resource address matches code.
- Confirm ID belongs to the intended rule.
- Back up remote state/version first.
- Review plan after import.

Production recommendation: define resources in Terraform before creating them where possible. If emergency manual change is needed, record exact resource/rule ID and import promptly.

---

# STAGE 8 — Other troubleshooting playbook

## 8.1 `Invalid configuration line in .env`

Likely causes:
- malformed `KEY=value`
- pasted shell command in `.env`
- unsupported key
- unbalanced quotes
- spaces/newline corruption

Commands:

```bash
sed -n '1,120p' .env
bash -n scripts/lib/config.sh
```

Do not share `.env` output publicly. Redact private values.

## 8.2 AWS credentials / wrong identity

```bash
aws configure list
aws sts get-caller-identity
```

For named profile:

```bash
aws sts get-caller-identity --profile <PROFILE>
```

Remember:
- local workstation credentials may differ from EC2 instance role.
- SSM access identity and EKS provisioning identity may be different.
- IAM authorization errors are not network timeout errors.

## 8.3 SSM target not Online

Check EC2 state:

```bash
aws ec2 describe-instances \
  --instance-ids <INSTANCE_ID> \
  --region <REGION>
```

Check SSM registration:

```bash
aws ssm describe-instance-information \
  --filters Key=InstanceIds,Values=<INSTANCE_ID> \
  --region <REGION>
```

Check:
- EC2 instance role includes SSM core policy.
- SSM agent installed/running.
- outbound HTTPS to required SSM endpoints or VPC endpoints.
- DNS and route path.
- correct Region/account.
- local Session Manager plugin installed.

## 8.4 Ansible dynamic inventory empty

```bash
source scripts/lib/config.sh
load_project_config
export AWS_DEFAULT_PROFILE="$AWS_PROFILE"
cd ansible
source .venv/bin/activate
ansible-inventory --graph
```

Check:
- region env variable
- tags Name/Project/Environment
- instance state running
- AWS identity and `ec2:DescribeInstances` permission
- amazon.aws collection installed

## 8.5 Ansible SSM S3 transfer failure

Check:
- S3 bucket exists, same region, private.
- local Ansible controller identity can list/read/write/delete required objects.
- `ANSIBLE_AWS_SSM_BUCKET_NAME` correct.
- SSM connection plugin and collection installed.
- EC2 instance Online.

## 8.6 Terraform backend initialization error

```bash
terraform init -reconfigure -backend-config=backend.hcl
```

Use `-reconfigure` only when intentionally changing backend config. Do not casually use `-migrate-state`; migration must be planned and backed up.

Check:
- bucket exists
- correct Region
- state key
- IAM S3 permissions
- lockfile permissions
- account identity

## 8.7 Terraform plan proposes unexpected destroy/replacement

Stop. Do not apply. Inspect:

```bash
terraform plan
terraform state list
terraform state show <RESOURCE_ADDRESS>
terraform show
```

Compare variables, provider/Region, state backend, resource IDs, immutable attributes, and provider version. Never use `terraform destroy` as a generic fix.

## 8.8 Kubernetes nodes NotReady

```bash
kubectl get nodes -o wide
kubectl describe node <NODE_NAME>
kubectl get pods -A -o wide
kubectl get events -A --sort-by=.lastTimestamp
```

Investigate:
- node IAM policies
- CNI permissions and pod IP capacity
- subnet free IPs
- NAT/endpoint access for bootstrap/image pulls
- security groups/NACLs/routes
- node group health and EC2 capacity
- Spot interruption/capacity shortage

## 8.9 Pod CrashLoopBackOff

```bash
kubectl get pods -A
kubectl describe pod <POD> -n <NAMESPACE>
kubectl logs <POD> -n <NAMESPACE>
kubectl logs <POD> -n <NAMESPACE> --previous
kubectl get events -n <NAMESPACE> --sort-by=.lastTimestamp
```

Check application exit, command/args, env/config/secrets, probes, resource limits, volume mounts and dependencies.

## 8.10 Pod Pending

```bash
kubectl describe pod <POD> -n <NAMESPACE>
kubectl get nodes
kubectl describe nodes
kubectl get events -A --sort-by=.lastTimestamp
```

Common causes: insufficient CPU/memory, taints/tolerations, node selectors/affinity, PVC not bound, topology constraints, unavailable Spot capacity.

## 8.11 LoadBalancer service stuck Pending

```bash
kubectl get svc -A
kubectl describe svc <SERVICE> -n <NAMESPACE>
kubectl get events -A --sort-by=.lastTimestamp
```

Check subnet discovery tags, IAM permissions for controller, public/private subnet intent, controller/add-on configuration, and security groups. A LoadBalancer can create billable AWS resources.

---

# STAGE 9 — Kubernetes learning commands and production alternatives

## 9.1 Cluster overview

```bash
kubectl cluster-info
kubectl get nodes -o wide
kubectl get pods -A
kubectl get svc -A
kubectl get namespaces
kubectl get events -A --sort-by=.lastTimestamp
```

Production tip: add `-o wide`, `-o yaml`, `-n <namespace>`, `-A` intentionally; avoid dumping secrets.

## 9.2 Deploy a sample application

```bash
kubectl create deployment web --image=nginx:stable --replicas=2
kubectl get deployments
kubectl get pods -o wide
kubectl rollout status deployment/web
```

Expose it internally:

```bash
kubectl expose deployment web \
  --name web-svc \
  --port 80 \
  --target-port 80 \
  --type ClusterIP
```

Verify:

```bash
kubectl get svc web-svc
kubectl describe svc web-svc
```

Clean up:

```bash
kubectl delete svc web-svc
kubectl delete deployment web
```

Production alternative: use declarative YAML/Helm, image tags pinned to immutable digest, probes, resource requests/limits, security context, PodDisruptionBudget, network policy, and GitOps rather than imperative ad-hoc commands.

## 9.3 Useful imperative vs declarative comparison

| Learning/diagnostic command | Production approach |
|---|---|
| `kubectl create deployment ...` | Version-controlled Deployment manifest or Helm chart |
| `kubectl expose ...` | Service manifest / chart |
| `kubectl edit` | Change Git source and deploy through CI/CD/GitOps |
| `kubectl set image` | Commit image reference update; rollout via pipeline |
| `kubectl delete pod` | Diagnose controller/probe/resource issue first |
| `kubectl apply -f` | Valid for declarative workflow when manifest is version-controlled |

---

# STAGE 10 — Terraform and Linux commands: what they actually do

## 10.1 Terraform command lifecycle

```bash
terraform init
```
Initializes working directory, backend, providers, modules.

```bash
terraform fmt -recursive
```
Formats Terraform files under current directory.

```bash
terraform fmt -check
```
Checks formatting without changing files.

```bash
terraform validate
```
Checks syntax/internal configuration consistency; it does not prove AWS permissions or actual service availability.

```bash
terraform plan
```
Compares configuration with state/real infrastructure and proposes changes.

```bash
terraform apply
```
Executes approved changes.

```bash
terraform output
```
Reads outputs from state.

```bash
terraform state list
```
Lists resources tracked in state.

```bash
terraform state show <ADDRESS>
```
Shows one tracked resource's attributes.

```bash
terraform import <ADDRESS> <ID>
```
Associates an existing real resource with a Terraform resource address; code must already exist.

```bash
terraform providers
```
Shows provider requirements.

```bash
terraform destroy
```
Destroys resources managed by the current state. Use only after ownership review; never run in the wrong repository/backend.

## 10.2 Linux/Git commands

```bash
pwd                 # current directory
ls -lah             # detailed listing including hidden files
find . -maxdepth 2 -type f
grep -R "pattern" .
cat file            # print file
less file           # page through file
head -40 file       # first 40 lines
tail -f logfile     # follow log output
chmod +x script.sh  # add execute permission
bash -n script.sh   # syntax check Bash
command -v aws      # find executable path
which terraform     # locate executable
```

Git:

```bash
git status --short
git diff
git diff --cached
git add <FILE>
git commit -m "message"
git pull --ff-only origin main
git push origin main
git log -5 --oneline
```

Before pulling when local modifications exist:

```bash
git status --short
git stash push -u -m "WIP: save local changes"
git pull --ff-only origin main
git stash list
git stash pop
```

`-u` includes untracked files. Inspect conflicts carefully. Never stash/pop blindly when multiple unrelated work items exist.

## 10.3 AWS CLI diagnostics

```bash
aws sts get-caller-identity
aws ec2 describe-vpcs --region <REGION>
aws ec2 describe-subnets --filters Name=vpc-id,Values=<VPC_ID> --region <REGION>
aws ec2 describe-security-groups --group-ids <SG_ID> --region <REGION>
aws eks describe-cluster --name <CLUSTER> --region <REGION>
aws eks describe-nodegroup --cluster-name <CLUSTER> --nodegroup-name <NODEGROUP> --region <REGION>
aws ssm describe-instance-information --region <REGION>
```

Prefer `--query` and `--output table/json/text` to filter large responses.

---

# STAGE 11 — Git hygiene, secrets and state safety

## 11.1 Files that must remain private/local

Never commit:
- `.env`
- `terraform.tfvars`
- `backend.hcl` if it contains private backend details
- `*.tfstate`, `*.tfstate.backup`
- `.terraform/`
- credentials, access keys, session tokens
- private keys/certificates
- saved plan files (`tfplan`)
- unredacted logs containing account/resource identifiers

Commit:
- `.tf` source
- `.tfvars.example` with placeholders
- `backend.hcl.example` with generic placeholder values
- `.terraform.lock.hcl`
- README and knowledge documentation after review
- scripts and Ansible roles/playbooks

## 11.2 Important repository hygiene findings to fix

During repository inspection, two template/documentation issues were identified:

1. `backend.hcl.example` in the EKS repository currently contains a maintainer-specific S3 bucket name. Replace it with a generic placeholder before treating the public repo as reusable. Do not copy the current example value into another environment.
2. `terraform.tfvars.example` should include `jump_server_security_group_id = "sg-REPLACE_ME"` because the current Terraform variable is required and has no default. Without it, a fresh user who copies the example will get a missing required variable error.
3. Keep `README.md` focused on quick-start and deployment. Put deep code walkthroughs here in `KNOWLEDGE.md`.
4. Review Repo 02 `scripts/setup.sh` tool versions and hard-coded kubeconfig cluster/Region. The script's fallback Terraform/kubectl versions may not match the currently deployed environment. Make versions configurable and test compatibility.
5. Guard `.bashrc` alias/completion append operations to prevent duplicates on repeated script runs.
6. Verify that public examples and docs never expose private account IDs, bucket names, IPs or local usernames.

Do not make these changes by copying private values from the live lab into public examples.

## 11.3 Git safe workflow

```bash
git status --short
git diff --check
git diff
git add KNOWLEDGE.md
git diff --cached
git commit -m "docs: add end-to-end DevOps learning knowledge guide"
git push origin main
```

After pushing:

```bash
git status
git log -1 --oneline
```

Expected: branch matches `origin/main`, working tree clean.

---

# STAGE 12 — Cost, security, operations

## 12.1 Cost items to monitor

- EC2 Jump Server
- EKS control plane hourly charge
- Worker EC2 instances (Spot)
- NAT Gateway hourly and per-GB processing
- Elastic IP/public IPv4 charges as applicable
- EBS volumes and snapshots
- Load Balancers created by Kubernetes Services/Ingress
- CloudWatch logs/metrics/alarms
- S3 state and transfer storage/requests
- Data transfer

Cost-safe practice:
- Check resources before/after each lab.
- Delete temporary LoadBalancer services after practice.
- Scale node groups down only when safe and understand minimum size.
- Destroy EKS resources when not in use if the learning schedule allows.
- Keep Terraform state bucket and state history; do not delete backend as a shortcut.
- Destroy Repo 02 before Repo 01 because Repo 02 depends on Repo 01 network.

## 12.2 Safe destroy order

1. Delete Kubernetes LoadBalancer services and other resources that create AWS dependencies.
2. Run `terraform plan -destroy` in Repository 02 and review.
3. Destroy Repository 02 only after confirming correct backend/state.
4. Verify EKS, NAT, EIP, private subnets, node group and dependent resources are gone.
5. Keep state bucket until state is no longer needed and retention requirements are satisfied.
6. Only then consider destroying Repository 01.
7. Never destroy Repo 01 first while Repo 02 still depends on its VPC/public subnet/IGW.

Commands:

```bash
terraform plan -destroy
terraform destroy
```

Do not run from an uncertain directory. Verify `pwd`, backend config, AWS identity, and state first.

---

# STAGE 13 — Production design recommendations

| Area | Learning lab implementation | Production recommendation |
|---|---|---|
| Identity | AWS CLI/profile or attached role | IAM Identity Center/assumed roles, OIDC CI, least privilege |
| Terraform state | S3 remote backend with lockfile | Versioning, encryption, strict bucket policy, audit, recovery process |
| Network | Existing VPC, one NAT | Multi-AZ egress, endpoints, centralized network governance |
| Jump access | Public-subnet EC2 via SSM | Private SSM endpoints, hardened image, session logging, patching |
| EKS API | Public + private | Private-only where feasible; controlled access paths |
| Worker capacity | Spot node group | Mixed Spot/On-Demand, diversified types, disruption planning |
| IAM for pods | OIDC/IRSA | IRSA or EKS Pod Identity according to platform standards |
| Secrets | Do not put secrets in Git | Secrets Manager/Parameter Store + CSI/external secrets pattern |
| Observability | Basic kubectl checks | Control plane logs, metrics, dashboards, alerts, traces, log retention |
| Delivery | Manual Terraform/kubectl | CI/CD, policy checks, image scanning, GitOps, approvals |
| Security | SG-based TCP 443 access | Threat modeling, least privilege, restricted egress, audit and policy controls |
| Resilience | Two AZ subnets, one NAT | Multi-AZ egress, tested recovery, capacity and disruption controls |

---

# STAGE 14 — Learning roadmap and interview checkpoints

## Foundation

- Explain VPC, CIDR, subnet, route table, IGW, NAT Gateway.
- Explain public vs private subnet using effective route table.
- Explain IAM role vs instance profile vs policy.
- Explain SSM vs SSH.
- Explain Terraform root module, child module, provider, resource, data source, variable, output, state and backend.

## EKS core

- Explain control plane vs data plane.
- Explain managed node group.
- Explain VPC CNI, CoreDNS and kube-proxy.
- Explain OIDC and IRSA.
- Explain EBS CSI and PersistentVolume lifecycle.
- Explain public/private EKS endpoint access.
- Explain cluster SG vs node SG.

## Troubleshooting

- DNS resolves but TCP 443 times out: investigate route, SG, NACL, endpoint mode.
- TCP succeeds but kubectl gets Unauthorized: investigate AWS identity and EKS access entries/authentication mapping.
- kubectl gets Forbidden: investigate Kubernetes RBAC/access policy.
- Node NotReady: investigate CNI, kubelet, IAM, subnet IPs, routes, capacity.
- Pod Pending: inspect scheduler events, requests, taints, affinity, PVC.
- Pod CrashLoopBackOff: logs, previous logs, probes, config, dependencies.
- PVC Pending: StorageClass, EBS CSI controller, IAM/OIDC, AZ/topology.

## Interview answer framework

Use this order in a production scenario:

1. Clarify symptom and scope.
2. Identify the layer: identity, DNS, routing, SG/NACL, Kubernetes control plane, node, pod, application.
3. Run read-only diagnostics first.
4. Compare expected vs actual.
5. Apply the smallest safe fix.
6. Verify recovery.
7. Add monitoring/runbook/prevention.
8. Document root cause and ownership/state changes.

---

# STAGE 15 — Lab history: what we actually did and learned

This section captures the project journey without exposing live identifiers.

1. Created the foundational Jump Server automation in Repository 01.
2. Deployed a Jump Server through Terraform and configured it through Ansible.
3. Used SSM Session Manager instead of PEM/SSH.
4. Created Repository 02 as a separate EKS Terraform project with its own state.
5. Reused existing VPC/public subnet through Terraform data sources.
6. Created two private subnets, NAT Gateway/EIP and private routing.
7. Created EKS control plane, managed Spot node group, IAM roles and OIDC.
8. Installed EKS managed add-ons including VPC CNI, CoreDNS, kube-proxy and EBS CSI.
9. Investigated EKS API connectivity from Jump Server.
10. Confirmed DNS resolution but TCP 443 connectivity failed.
11. Identified missing ingress permission from Jump Server SG to EKS cluster SG.
12. Added a manual AWS rule to restore connectivity.
13. Added the equivalent Terraform resource and required variable.
14. Imported the already-existing rule into Terraform state to prevent duplicate creation.
15. Ran `terraform fmt -check`, `terraform validate`, and `terraform plan`.
16. Reached `No changes. Your infrastructure matches the configuration.`
17. Stashed local Terraform changes before pulling the updated README from GitHub.
18. Pulled the README update, restored the stash, revalidated Terraform, and confirmed no infrastructure drift.
19. Committed/pushed `variables.tf` and `security_groups.tf` to Repository 02.
20. Confirmed Git working tree clean and local `main` synchronized with `origin/main`.

## 15.1 Important Git incident: preserving local work while pulling

Observed local changes:
- modified `variables.tf`
- untracked `security_groups.tf`

Safe process used:

```bash
git status --short
git stash push -u -m "WIP: EKS security group Terraform changes"
git stash list
git pull origin main
git stash pop
git status --short
```

Why `-u` matters: ordinary stash does not include untracked files by default; `-u` includes them.

Then reviewed, staged, committed and pushed:

```bash
git diff -- variables.tf
cat security_groups.tf
git add variables.tf security_groups.tf
git diff --cached
git commit -m "fix: manage jump server access to EKS API with Terraform"
git push origin main
git status
git log -1 --oneline
```

Git first rejected commit because `user.name` was empty. Identity was configured on the Jump Server:

```bash
git config --global user.name "<GITHUB_USERNAME>"
git config --global user.email "<GITHUB_NOREPLY_EMAIL>"
```

Use your own GitHub identity. Do not publish personal email if you prefer GitHub noreply.

---

# FINAL CHECKLIST

Before considering this lab reproducible:

- [ ] Repo 01 and Repo 02 have separate Terraform state.
- [ ] Repo 01 outputs are current and belong to the intended account/Region.
- [ ] SSM access works without inbound SSH.
- [ ] Jump Server IAM role is not confused with EKS provisioning permissions.
- [ ] Repo 02 backend bucket is owned by the learner and protected.
- [ ] `terraform.tfvars` contains the current Jump Server SG ID.
- [ ] Private subnet CIDRs do not overlap.
- [ ] EKS API access CIDRs are restricted.
- [ ] Terraform plan has been reviewed before apply/destroy.
- [ ] EKS cluster SG allows only the intended Jump Server SG on TCP 443.
- [ ] Existing manual resources are imported into state where Terraform should own them.
- [ ] Nodes and system pods are healthy.
- [ ] Costly resources are tracked and cleaned up after practice.
- [ ] Public GitHub examples contain no real account IDs, resource IDs, IPs, bucket names, credentials or private config.
- [ ] `git status` is clean after documentation/code commits.

**Core lesson:** Terraform describes and manages cloud infrastructure; Ansible configures machines; shell scripts orchestrate workflows; AWS IAM controls identity/permissions; networking controls reachability; Kubernetes schedules and operates workloads. Production troubleshooting means checking these layers separately rather than treating every failure as a Terraform or Kubernetes issue.
