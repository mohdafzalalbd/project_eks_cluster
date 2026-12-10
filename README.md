# Amazon EKS on an Existing AWS VPC — Terraform Learning Lab

A reusable, hands-on AWS DevOps learning project. This repository provisions an Amazon EKS cluster with Terraform by reusing the VPC and Jump Server created by a separate repository.

This is **Repository 02** in a two-repository workflow:

1. **Repository 01 — [AWS DevOps Jump Server Automation](https://github.com/mohdafzalalbd/aws-devops-jump-server-automation):** creates the foundational VPC, public subnet, Internet Gateway, security group, IAM instance profile and SSM-managed Jump Server.
2. **Repository 02 — [AWS EKS Cluster](https://github.com/mohdafzalalbd/project_eks_cluster) (this repository):** reuses that network and creates private subnets, NAT Gateway, EKS, managed worker nodes, IAM/OIDC integration, add-ons and the EKS API access rule.

> **Important:** These repositories have separate Terraform configurations and separate state. Repository 02 does not own the VPC, public subnet, Internet Gateway or Jump Server. Never point both repositories at the same Terraform state.

## Contents

- [What you will learn](#what-you-will-learn)
- [Architecture and ownership](#architecture-and-ownership)
- [Prerequisites](#prerequisites)
- [End-to-end deployment](#end-to-end-deployment)
- [Configure Repository 02](#configure-repository-02)
- [Deploy and verify EKS](#deploy-and-verify-eks)
- [Kubernetes practice](#kubernetes-practice)
- [Troubleshooting](#troubleshooting)
- [Cost and security](#cost-and-security)
- [Destroy and rebuild](#destroy-and-rebuild)
- [Git hygiene](#git-hygiene)

## What you will learn

- Deploy and access a Jump Server using AWS Systems Manager Session Manager (SSM).
- Work with two independent Git repositories and Terraform states.
- Reuse an existing VPC and public subnet through Terraform data sources.
- Create private subnets across two Availability Zones and configure NAT-based outbound connectivity.
- Deploy an EKS control plane and managed Spot node group.
- Configure IAM roles, OIDC, EKS managed add-ons and EBS CSI integration.
- Troubleshoot the network path from a Jump Server to the private EKS API endpoint.
- Use Terraform plan, apply, import, state and destroy safely.

This is a **cost-conscious learning lab**, not a production-ready highly available architecture.

## Architecture and ownership

### Logical architecture

```mermaid
flowchart TB
    DEV["Your workstation / WSL"]
    R1["Repository 01<br/>Jump Server Automation"]
    JS["Jump Server EC2<br/>Existing public subnet<br/>SSM managed"]
    R2["Repository 02<br/>EKS Terraform"]
    VPC["Existing VPC<br/>Owned by Repository 01"]
    PUB["Existing public subnet"]
    NAT["NAT Gateway + Elastic IP<br/>Owned by Repository 02"]
    P1["Private subnet<br/>AZ 1"]
    P2["Private subnet<br/>AZ 2"]
    EKS["Amazon EKS control plane"]
    NG["Managed worker node group<br/>Spot capacity"]

    DEV --> R1
    R1 --> VPC
    DEV -->|"SSM Session Manager"| JS
    JS -->|"Clone and run Terraform"| R2
    R2 --> VPC
    VPC --> PUB
    PUB --> NAT
    NAT --> P1
    NAT --> P2
    P1 --> NG
    P2 --> NG
    JS -->|"kubectl / HTTPS 443"| EKS
    EKS --> NG
```

### Network flow

- The Jump Server runs in the existing public subnet created by Repository 01.
- SSM is used for administration; inbound SSH is not required in this lab design.
- EKS worker nodes run in two private subnets in separate Availability Zones.
- The private subnets use one NAT Gateway for outbound internet access.
- The EKS control plane is AWS-managed; worker nodes are EC2 instances in private subnets.
- Public and private EKS API endpoint access are enabled by this lab configuration. The public endpoint is restricted by `eks_public_access_cidrs`.
- When `kubectl` runs on the Jump Server, it can use the private EKS endpoint. The Jump Server security group must be allowed to reach TCP 443 on the EKS cluster security group.

### Resource ownership

| Resource | Owner |
|---|---|
| VPC, public subnet, Internet Gateway and public routing | Repository 01 |
| Jump Server EC2, security group, IAM role/profile and SSM setup | Repository 01 |
| EKS private subnets | Repository 02 |
| NAT Gateway, Elastic IP and private route table | Repository 02 |
| EKS cluster and cluster IAM role | Repository 02 |
| Managed node group and worker IAM role | Repository 02 |
| OIDC provider and EBS CSI IAM integration | Repository 02 |
| EKS managed add-ons | Repository 02 |
| EKS API ingress rule from Jump Server SG on TCP 443 | Repository 02 |
| Specific EKS discovery tags on existing public subnet | Repository 02 manages only those tag keys |

**Ownership rule:** Repository 02 reads the existing VPC and public subnet. It must not create or destroy them. Destroy EKS before destroying Repository 01 infrastructure.

## Prerequisites

You need:

- An AWS account and a Region where your selected EKS Kubernetes version is supported.
- Git and access to both public GitHub repositories.
- A local Linux/WSL workstation with AWS CLI configured for Repository 01.
- Repository 01 deployed successfully, with the Jump Server showing **Online** in Systems Manager.
- Permission to start an SSM session.
- Terraform, AWS CLI v2 and `kubectl` available on the Jump Server. Repository 01's Ansible setup installs lab tools; verify versions on your instance.
- An approved AWS identity with permissions to provision the EKS resources.
- A dedicated S3 bucket for Repository 02's Terraform state, with versioning, encryption and public access blocking enabled.
- Two unused, non-overlapping private subnet CIDRs inside the existing VPC.
- Two available Availability Zones in the selected Region.

### IAM warning

The Jump Server's SSM instance role provides Systems Manager connectivity. It does **not** automatically grant permission to create EKS, networking or IAM resources.

Use an approved provisioning role with permissions required by this Terraform project. Prefer role assumption and least privilege. Do not store long-lived IAM user access keys on the Jump Server, in shell history, Terraform variables or Git. Do not treat broad AdministratorAccess as a permanent production solution.

## End-to-end deployment

### Step 1 — Deploy Repository 01 on your workstation

Follow the current instructions in [Repository 01](https://github.com/mohdafzalalbd/aws-devops-jump-server-automation). Its README explains local prerequisites, private configuration, S3 transfer bucket, Terraform/Ansible setup, deployment approval and SSM validation.

Typical workflow after cloning and configuring Repository 01:

```bash
git clone https://github.com/mohdafzalalbd/aws-devops-jump-server-automation.git
cd aws-devops-jump-server-automation

# Follow Repository 01 README to install prerequisites and configure .env.
./scripts/setup.sh

# Review the Terraform plan and approve only if it is correct.
./scripts/rebuild-jump-server.sh
```

Do not copy another person's `.env`, AWS profile, bucket name or Terraform variables. Use the example files and instructions to configure your own account.

Wait for Terraform and Ansible to complete. Confirm that the Jump Server is registered and Online in Systems Manager.

### Step 2 — Retrieve current Repository 01 outputs

From Repository 01's documented Terraform working directory, retrieve the outputs. These are the output names used by the lab:

```bash
terraform output -raw vpc_id
terraform output -raw public_subnet_id
terraform output -raw jump_server_instance_id
terraform output -raw jump_server_security_group_id
```

Record the values for this deployment. If an output is unavailable in your version, inspect that repository's outputs or retrieve the live resource ID using AWS CLI. Never reuse IDs from an old deployment.

Inspect the VPC and subnets:

```bash
aws ec2 describe-vpcs --region <REGION> --output table

aws ec2 describe-subnets \
  --filters Name=vpc-id,Values=<YOUR_VPC_ID> \
  --region <REGION> \
  --query 'Subnets[*].[SubnetId,CidrBlock,AvailabilityZone,State]' \
  --output table
```

Confirm your proposed private subnet CIDRs are inside the VPC and do not overlap existing subnets.

### Step 3 — Connect to the Jump Server using SSM

Run on your workstation:

```bash
aws sts get-caller-identity

aws ssm start-session \
  --target <YOUR_JUMP_SERVER_INSTANCE_ID> \
  --region <REGION>
```

Inside the SSM session:

```bash
hostname
aws --version
terraform version
kubectl version --client
aws sts get-caller-identity
```

Confirm the AWS account and identity. Before provisioning EKS, ensure the active identity is the approved EKS provisioning identity.

### Step 4 — Clone Repository 02 on the Jump Server

Run inside the SSM session:

```bash
mkdir -p ~/devops-projects
cd ~/devops-projects

git clone https://github.com/mohdafzalalbd/project_eks_cluster.git
cd project_eks_cluster

git remote -v
ls -la
```

If the repository already exists on the Jump Server, inspect local changes before updating:

```bash
cd ~/devops-projects/project_eks_cluster
git status --short
git pull
```

Do not overwrite uncommitted work.

## Configure Repository 02

After cloning, configure **your own** backend, network IDs, Jump Server security group ID and public API allowlist.

### Step 5 — Configure a dedicated Terraform S3 backend

The public repository must not depend on the maintainer's private state bucket. Create a dedicated S3 bucket in your AWS account and Region. Enable:

- S3 bucket versioning.
- Server-side encryption.
- S3 Block Public Access.
- Terraform state locking using S3 lockfiles (`use_lockfile = true`).

Use a globally unique bucket name. Do not use Repository 01's Ansible transfer bucket as the EKS Terraform backend.

Copy and edit the example:

```bash
cp backend.hcl.example backend.hcl
nano backend.hcl
```

Set your own bucket and state key:

```hcl
bucket       = "YOUR-UNIQUE-TERRAFORM-STATE-BUCKET"
key          = "project_eks_cluster/terraform.tfstate"
region       = "YOUR_AWS_REGION"
encrypt      = true
use_lockfile = true
```

The AWS identity used by Terraform needs permissions to read/write the state object and manage its lockfile. Keep the bucket and state key persistent across EKS destroy/recreate cycles. Do not delete the state object to reset the lab.

### Step 6 — Configure terraform.tfvars

Copy the example:

```bash
cp terraform.tfvars.example terraform.tfvars
nano terraform.tfvars
```

Update these values using the **current outputs from your own Repository 01 deployment**:

| Variable | What to enter |
|---|---|
| `aws_region` | Region used by the existing VPC and Jump Server |
| `vpc_id` | Current VPC ID from Repository 01 |
| `public_subnet_id` | Current public subnet ID from Repository 01 |
| `jump_server_security_group_id` | Current Jump Server security group ID from Repository 01 |
| `private_subnet_1a_cidr` | Unused CIDR inside your VPC |
| `private_subnet_1b_cidr` | Second unused, non-overlapping CIDR inside your VPC |
| `az_1a`, `az_1b` | Two available AZs in your Region |
| `eks_public_access_cidrs` | Trusted workstation public IPv4 address with `/32` |

Example only — replace placeholders with your own values:

```hcl
project_name = "my-devops-lab"
environment  = "learning"
owner        = "platform-team"
aws_region   = "ap-south-1"

vpc_id           = "vpc-REPLACE_ME"
public_subnet_id = "subnet-REPLACE_ME"
jump_server_security_group_id = "sg-REPLACE_ME"

private_subnet_1a_cidr = "10.0.2.0/24"
private_subnet_1b_cidr = "10.0.3.0/24"

az_1a = "ap-south-1a"
az_1b = "ap-south-1b"

cluster_name = "my-devops-lab-eks"
eks_version  = "1.36"

eks_public_access_cidrs = ["YOUR_WORKSTATION_PUBLIC_IP/32"]
cluster_enabled_log_types = []

node_instance_types     = ["t3.medium", "t3a.medium"]
node_group_min_size     = 2
node_group_desired_size = 2
node_group_max_size     = 3
node_disk_size          = 20
```

The values are examples from the learning lab, not universal recommendations. Verify EKS version support, instance availability, CIDR capacity and cost in your Region.

#### Which public IP belongs in the EKS allowlist?

`eks_public_access_cidrs` controls clients connecting to the **public** EKS API endpoint. Use the public IP of the workstation/network that needs public endpoint access. Do not automatically put the Jump Server's public IP there.

When using the private endpoint from the Jump Server, traffic travels inside the VPC. The private endpoint still requires correct networking and security group permissions.

### Step 7 — Verify identity and network inputs

Before Terraform initialization:

```bash
aws sts get-caller-identity

aws ec2 describe-vpcs \
  --vpc-ids <YOUR_VPC_ID> \
  --region <REGION>

aws ec2 describe-subnets \
  --subnet-ids <YOUR_PUBLIC_SUBNET_ID> \
  --region <REGION>

aws ec2 describe-security-groups \
  --group-ids <YOUR_JUMP_SERVER_SECURITY_GROUP_ID> \
  --region <REGION>
```

Confirm all IDs belong to the same AWS account, Region and VPC. Recheck the subnet inventory for CIDR conflicts. Confirm the public subnet has a working route to the Internet Gateway; Repository 02 creates its NAT Gateway in that public subnet.

## Deploy and verify EKS

### Step 8 — Initialize, format and validate

From the Repository 02 root directory on the Jump Server:

```bash
terraform init -backend-config=backend.hcl
terraform fmt -recursive
terraform validate
```

Terraform must initialize against **your own EKS state key**. Do not point this repository at Repository 01's state.

### Step 9 — Generate and review the plan

```bash
terraform plan -out=tfplan
```

Review the complete plan. The EKS project creates resources such as:

- Two private subnets.
- NAT Gateway and Elastic IP.
- Private route table and subnet associations.
- EKS control plane and cluster IAM role.
- Managed Spot node group and worker IAM resources.
- OIDC provider.
- VPC CNI, CoreDNS, kube-proxy and EBS CSI managed add-ons.
- EBS CSI IAM integration.
- EKS discovery tags on the existing public subnet.
- An ingress rule allowing the Jump Server security group to reach the EKS API on TCP 443.

The exact resource count can vary. Do not use a historical resource count as an approval criterion.

The plan must **not** create, replace or destroy the existing VPC, public subnet, Internet Gateway, Jump Server EC2 instance, Jump Server security group or Jump Server IAM role/profile.

If the plan proposes unexpected changes, stop and investigate. Never approve a plan you do not understand.

### Step 10 — Apply the reviewed plan

```bash
terraform apply tfplan
```

Wait for Terraform to finish. EKS cluster and managed node group creation can take several minutes.

If the saved plan becomes stale or apply fails after infrastructure changes, generate a fresh plan and review it. Do not repeatedly apply an old plan.

### Step 11 — Configure kubectl

Use the cluster name and Region from your `terraform.tfvars`:

```bash
aws eks update-kubeconfig \
  --name <YOUR_EKS_CLUSTER_NAME> \
  --region <YOUR_AWS_REGION>
```

### Step 12 — Verify nodes, system pods and add-ons

```bash
kubectl cluster-info
kubectl get nodes -o wide
kubectl get pods -A -o wide
kubectl get svc -A

aws eks list-nodegroups \
  --cluster-name <YOUR_EKS_CLUSTER_NAME> \
  --region <YOUR_AWS_REGION>

aws eks list-addons \
  --cluster-name <YOUR_EKS_CLUSTER_NAME> \
  --region <YOUR_AWS_REGION>
```

Expected validation:

- EKS cluster status is `ACTIVE`.
- Managed node group status is `ACTIVE`.
- Worker nodes become `Ready`.
- CoreDNS, aws-node (VPC CNI), kube-proxy and EBS CSI pods are healthy.
- EKS add-ons report healthy status.

Inspect add-on details when needed:

```bash
aws eks describe-addon \
  --cluster-name <YOUR_EKS_CLUSTER_NAME> \
  --addon-name aws-ebs-csi-driver \
  --region <YOUR_AWS_REGION>

kubectl get pods -n kube-system -o wide
```

The EBS CSI driver enables Kubernetes persistent volumes backed by EBS. PVC testing can create billable storage. Delete test PVCs and volumes when finished, following the storage reclaim policy.

## Kubernetes practice

Start with a small workload:

```bash
kubectl create deployment nginx --image=nginx
kubectl get deployments
kubectl get pods -o wide

kubectl scale deployment nginx --replicas=3
kubectl get pods -o wide

kubectl expose deployment nginx \
  --port=80 \
  --target-port=80 \
  --type=ClusterIP

kubectl get svc nginx
```

Inspect and troubleshoot:

```bash
kubectl describe deployment nginx
kubectl describe pods
kubectl get events --sort-by=.metadata.creationTimestamp
kubectl logs deployment/nginx
```

Clean up:

```bash
kubectl delete service nginx
kubectl delete deployment nginx
```

Further exercises: YAML manifests, namespaces, ConfigMaps, Secrets, readiness/liveness probes, resource requests and limits, rolling updates, rollbacks, scheduling, topology spread, Helm and PersistentVolumeClaims.

Be careful with Kubernetes Services of type `LoadBalancer`: they can create billable AWS load balancers. Persistent volumes can leave billable EBS volumes behind.

## Troubleshooting

This section includes the two important networking/state issues encountered while building this lab, followed by other common failure patterns. Diagnose the failing layer before changing IAM, routes or security groups.

### Issue 1 — kubectl timed out connecting to the private EKS endpoint

**Symptom**

```text
dial tcp <PRIVATE_EKS_ENDPOINT_IP>:443: i/o timeout
```

The endpoint hostname resolved to a private IP, but `kubectl cluster-info` timed out. DNS resolution worked; TCP connectivity to port 443 did not.

**Root cause**

The EKS cluster security group did not have an ingress rule allowing HTTPS (TCP 443) from the Jump Server security group. Its self-referencing rule did not allow the Jump Server security group.

**Diagnostics**

1. Confirm that the cluster is active and retrieve its cluster security group ID:

```bash
aws eks describe-cluster \
  --name <CLUSTER_NAME> \
  --region <REGION> \
  --query 'cluster.[status,resourcesVpcConfig.clusterSecurityGroupId,resourcesVpcConfig.endpointPrivateAccess,resourcesVpcConfig.endpointPublicAccess]'
```

2. Retrieve the Jump Server security group ID from Repository 01 outputs.
3. Inspect the EKS cluster security group rules:

```bash
aws ec2 describe-security-group-rules \
  --filters Name=group-id,Values=<EKS_CLUSTER_SECURITY_GROUP_ID> \
  --region <REGION>
```

4. From the Jump Server, test DNS and TCP 443:

```bash
getent hosts <EKS_CLUSTER_ENDPOINT_HOSTNAME>
nc -vz -w 5 <RESOLVED_PRIVATE_IP> 443
kubectl cluster-info
```

**Fix**

The current Repository 02 Terraform configuration manages the ingress rule in `security_groups.tf`. It allows TCP 443 from `jump_server_security_group_id` to the EKS cluster security group. Set the current Jump Server security group ID in `terraform.tfvars`.

For a fresh deployment, Terraform creates this rule automatically.

If the rule already exists because it was created manually through AWS CLI or the Console, import it into the matching Terraform resource instead of creating a duplicate:

```bash
aws ec2 describe-security-group-rules \
  --filters Name=group-id,Values=<EKS_CLUSTER_SECURITY_GROUP_ID> \
  --region <REGION>

terraform import \
  aws_vpc_security_group_ingress_rule.jump_to_eks_api \
  <EXISTING_SECURITY_GROUP_RULE_ID>

terraform plan
```

Review any differences. In this lab, importing the existing rule exposed a tag-related in-place difference. After reviewing and applying the expected change, a later `terraform plan` returned:

```text
No changes. Your infrastructure matches the configuration.
```

The EKS cluster security group itself is created by EKS. Repository 02 manages the specific ingress rule, not ownership of the EKS-generated security group.

### Issue 2 — A manually created AWS security group rule was missing from Terraform state

**Why it happens**

A resource created through AWS CLI or the AWS Console exists in AWS, but Terraform does not automatically know that it should manage it. Terraform configuration and Terraform state must be reconciled.

**Correct approach**

1. Add the matching Terraform resource configuration.
2. Confirm the AWS security group rule ID and its attributes.
3. Import the existing rule into the correct Terraform resource address.
4. Run `terraform plan`.
5. Review and apply only expected differences, such as tags.
6. Run `terraform plan` again and confirm no drift.

Do not delete and recreate a working rule just to make Terraform aware of it. Verify the rule ID before importing it.

### Other common problems

| Symptom | What to check |
|---|---|
| `AccessDenied` during Terraform | Run `aws sts get-caller-identity`; verify the provisioning role and permissions for the failing resource. |
| `terraform init` cannot access S3 | Check bucket name, Region, state key, S3 permissions and lockfile permissions. |
| Data source cannot find VPC/subnet/IGW | Check account, Region, VPC ID, public subnet ID and IGW attachment. |
| CIDR overlap or subnet creation failure | List every subnet in the VPC; choose unused CIDRs inside the VPC range. |
| Public EKS endpoint timeout | Check the current client public IP and `eks_public_access_cidrs`. |
| Private EKS endpoint timeout | Check DNS, route path, cluster SG ingress from Jump Server SG on TCP 443, and NACLs if customized. |
| Node group not ACTIVE / nodes not Ready | Inspect node group health, node IAM role, private subnet routes, NAT egress, DNS and cluster networking. |
| Pods cannot pull images | Check node egress through NAT, DNS, image name/tag and registry permissions. |
| CoreDNS pods unhealthy | Check node readiness, VPC CNI, kube-system events and CoreDNS logs. |
| EBS PVC remains Pending | Describe the PVC; inspect events, EBS CSI add-on health, IAM/OIDC integration and StorageClass. |
| SSM session cannot start | Check SSM Online status, instance profile, SSM agent, outbound HTTPS connectivity and local Session Manager plugin. |

Useful diagnostics:

```bash
aws sts get-caller-identity
aws eks describe-cluster --name <CLUSTER_NAME> --region <REGION>
aws eks describe-nodegroup \
  --cluster-name <CLUSTER_NAME> \
  --nodegroup-name <NODEGROUP_NAME> \
  --region <REGION>

kubectl get nodes -o wide
kubectl get pods -A -o wide
kubectl get events -A --sort-by=.metadata.creationTimestamp
```

## Cost and security

### Cost considerations

This lab can create billable resources:

| Component | Cost consideration |
|---|---|
| EKS control plane | Hourly charge while the cluster exists |
| EC2 worker nodes | Spot pricing; instances may be interrupted |
| NAT Gateway | Hourly and data-processing charges |
| Elastic IP / public IPv4 | Charges depend on current AWS public IPv4 pricing and usage |
| EBS | Storage charges while volumes exist |
| Load Balancers | AWS charges for load balancers created by Kubernetes Services/controllers |
| CloudWatch | Log ingestion, storage and metrics can add costs |
| Jump Server | EC2, EBS and public IPv4 costs while running |

Architecture trade-offs:

- One NAT Gateway serves both private subnets to reduce cost. It is a single point of failure and is not a multi-AZ highly available design.
- Spot worker nodes reduce compute cost but can be interrupted. Use workloads that tolerate interruption.
- Control-plane logging is disabled by default (`cluster_enabled_log_types = []`). Enable it deliberately for observability exercises and budget for CloudWatch charges.
- The node group defaults to two desired nodes. Reduce or destroy resources when you are not practising.

Check current AWS pricing for your Region and monitor Billing / Cost Explorer. This README does not promise Free Tier eligibility or a fixed monthly cost.

### Security considerations

- Use SSM instead of exposing SSH to the internet.
- Keep the public EKS API allowlist restricted to trusted client IPs; use a single trusted IPv4 address with `/32` where appropriate.
- Use a dedicated EKS provisioning role and least privilege.
- Do not commit credentials, private keys, state files, local variables or saved plans.
- Keep Terraform state in a private, encrypted, versioned S3 bucket with public access blocked and lockfile support enabled.
- Review all Terraform plans before apply or destroy.
- Restrict outbound access further if adapting this lab for production.
- Perform a separate security review before production use.

## Destroy and rebuild

### Destroy only EKS and keep the Jump Server

Use the same Jump Server and EKS repository clone that created the resources.

1. Remove Kubernetes workloads that create external AWS resources, especially LoadBalancer Services and test persistent storage.
2. Check for remaining resources:

```bash
kubectl get svc -A
kubectl get pvc -A
```

3. Review the EKS destroy plan:

```bash
terraform plan -destroy
```

4. Confirm that the plan removes only EKS-owned resources. It must not destroy the existing VPC, public subnet, Internet Gateway or Jump Server.
5. Destroy:

```bash
terraform destroy
```

6. Verify that the EKS cluster, node group, add-ons, NAT Gateway, EIP, private subnets, route table, EKS IAM roles and OIDC provider are removed as expected.

Keep the EKS state bucket and state key. Do not delete the state object to reset the lab.

### Recreate EKS while keeping the Jump Server

After a successful EKS destroy:

```bash
cd ~/devops-projects/project_eks_cluster

aws sts get-caller-identity
terraform init -backend-config=backend.hcl
terraform fmt -check -recursive
terraform validate
terraform plan
```

Review the plan, then apply:

```bash
terraform apply
```

If the Jump Server and VPC still exist, their IDs should remain the same. Still verify the live values and public API allowlist before applying.

### Full rebuild after destroying Repository 01

If you destroy the Jump Server and foundational VPC, a later deployment of Repository 01 may create new VPC, public subnet, Jump Server and security group IDs.

After redeploying Repository 01, update these values in Repository 02's local `terraform.tfvars`:

1. `vpc_id`
2. `public_subnet_id`
3. `jump_server_security_group_id`
4. Private subnet CIDRs and AZs, if the new VPC design requires different values
5. `eks_public_access_cidrs`, if the trusted workstation's public IP changed

Also retrieve the new Jump Server instance ID for SSM.

Keep the EKS backend bucket and state key persistent. Before reusing EKS state after a full teardown, verify that the previous EKS resources were successfully destroyed and that the state reflects the completed destroy. Never delete a state object to force Terraform to recreate resources.

### Destroy the entire lab

**Order matters:**

1. Destroy EKS using Repository 02.
2. Verify EKS resources are gone.
3. Exit the SSM session.
4. Follow Repository 01's own documented destroy procedure from your workstation.
5. Verify foundational resources are removed as intended.

Never destroy the VPC or Jump Server first while EKS still depends on that network.

Do not automatically delete either S3 bucket during normal cleanup. Terraform state and Ansible transfer storage are separate dependencies; retire them only after confirming that no project uses them.

## Git hygiene

Keep reusable source and examples in Git. Keep local runtime configuration private.

**Commit:** Terraform `.tf` files, `.terraform.lock.hcl`, `README.md`, `backend.hcl.example`, `terraform.tfvars.example` and reusable scripts.

**Do not commit:**

- `.terraform/`
- `terraform.tfstate`, backups or state exports
- `backend.hcl`
- `terraform.tfvars`
- `tfplan`, `*.tfplan` or other saved plans
- AWS credentials, access keys, session tokens or private keys

Before committing:

```bash
git status --short
git diff --check
git check-ignore -v backend.hcl terraform.tfvars tfplan
```

Stage and inspect files deliberately. Do not blindly stage local configuration or generated artifacts.

## Final lifecycle checklist

### Start a learning session

- [ ] Deploy or confirm Repository 01 Jump Server.
- [ ] Confirm SSM status is Online and connect.
- [ ] Verify AWS identity and EKS provisioning permissions.
- [ ] Clone or update Repository 02.
- [ ] Configure your own S3 backend bucket and state key.
- [ ] Update VPC, public subnet and Jump Server security group IDs.
- [ ] Verify private subnet CIDRs, AZs and public API allowlist.
- [ ] Run Terraform init, format, validate and plan.
- [ ] Review the plan before applying.
- [ ] Deploy EKS and verify nodes, add-ons and system pods.

### End a session but keep the Jump Server

- [ ] Remove test workloads, LoadBalancer Services and test storage.
- [ ] Review and run the EKS destroy workflow.
- [ ] Verify EKS-owned resources are removed.
- [ ] Preserve the EKS state bucket and state history.

### Finish the entire lab

- [ ] Destroy EKS first.
- [ ] Verify EKS resources are removed.
- [ ] Destroy Repository 01 resources using its own documented procedure.
- [ ] Preserve or separately retire S3 buckets only after dependency review.

---

## Maintainer

Created as a practical AWS DevOps and Kubernetes learning project. Contributions, corrections and learning feedback are welcome through GitHub issues and pull requests.

**Core ownership principle:** Repository 01 creates and owns the foundational VPC and Jump Server. Repository 02 reuses that network and owns the EKS layer. Keep their Terraform states separate, destroy EKS first, and never publish credentials or account-specific local configuration.
