# AWS EKS Cluster on an Existing VPC — Terraform

A beginner-friendly, hands-on AWS DevOps learning project that provisions an Amazon EKS cluster using Terraform.

This repository is **Repository 02** in a two-repository learning setup:

1. **Repository 01 — Jump Server Automation:** creates the foundational VPC, public subnet, Internet Gateway, and SSM-managed Jump Server.
2. **Repository 02 — EKS Cluster (this repository):** reuses that existing VPC and creates private subnets, NAT Gateway, EKS, worker nodes, IAM integration, and EKS add-ons.

The two repositories have separate Terraform configurations and separate state ownership. This repository does **not** create or own the VPC, public subnet, Internet Gateway, or Jump Server.

> **Important:** The Jump Server's current EC2 role is intended for SSM access. It does not automatically grant permission to create EKS infrastructure. Configure an approved EKS provisioning role before running `terraform apply`. Do not store permanent AWS access keys on the Jump Server.

---

## 1. What you will learn

By completing this project, you will learn how to:

- Deploy and connect to an AWS Jump Server using Systems Manager Session Manager (SSM).
- Work with two independent Git repositories and Terraform states.
- Inspect and reuse an existing VPC and public subnet.
- Design public and private subnet architecture across Availability Zones.
- Provision a NAT Gateway and private routing.
- Deploy an Amazon EKS control plane and managed Spot node group.
- Configure EKS IAM roles, OIDC, and managed add-ons.
- Configure `kubectl` and operate Kubernetes workloads.
- Review Terraform plans and safely destroy only the infrastructure owned by this repository.
- Preserve Terraform state in an existing versioned S3 backend.

This is a practical learning lab. It is cost-conscious, but it is **not a production high-availability design**.

---

## 2. Two-repository workflow

### Repository 01 — Jump Server Automation

GitHub repository:

<https://github.com/mohdafzalalbd/aws-devops-jump-server-automation>

This repository owns the foundational network and administration host.

### Repository 02 — EKS Cluster

GitHub repository:

<https://github.com/mohdafzalalbd/project_eks_cluster>

This repository owns the EKS layer and its private networking.

### End-to-end lifecycle

1. On your local WSL Ubuntu machine, deploy the Jump Server using Repository 01's canonical deployment script.
2. Connect to the Jump Server using SSM Session Manager.
3. From the Jump Server, clone Repository 02.
4. Configure the EKS Terraform backend and variables.
5. Confirm the Jump Server has an approved EKS provisioning identity.
6. Run Terraform initialization, validation, and plan review.
7. Apply the EKS plan.
8. Configure `kubectl` and practise Kubernetes.
9. Destroy EKS when the practice session is finished.
10. Keep the Jump Server for the next session, or destroy it after EKS has been destroyed.

You do not need to recreate the Jump Server every time you recreate EKS. You can keep it running while you repeatedly create and destroy the EKS layer, but remember that the Jump Server itself continues to incur charges.

---

## 3. Architecture

### Logical architecture diagram

```mermaid
flowchart TB
    DEV["Developer workstation<br/>WSL Ubuntu"]
    R1["GitHub Repository 01<br/>Jump Server Automation"]
    R2["GitHub Repository 02<br/>EKS Terraform"]

    DEV -->|"Deploy using canonical script"| R1
    DEV -->|"SSM Session Manager"| JS
    JS -->|"Clone this repository"| R2
    JS -->|"Terraform using approved EKS role"| EKS

    subgraph AWS["AWS account — ap-south-1"]
      subgraph VPC["Existing VPC — 10.0.0.0/16<br/>Owned by Repository 01"]
        IGW["Internet Gateway"]
        PUB["Existing public subnet<br/>10.0.1.0/24<br/>ap-south-1a"]
        JS["Jump Server EC2<br/>SSM access"]
        NAT["NAT Gateway + Elastic IP<br/>EKS project resource"]
        RT["EKS private route table"]
        PRIV1["Private subnet<br/>10.0.2.0/24<br/>ap-south-1a"]
        PRIV2["Private subnet<br/>10.0.3.0/24<br/>ap-south-1b"]
        IGW --- PUB
        PUB --- JS
        PUB --- NAT
        NAT --- RT
        RT --- PRIV1
        RT --- PRIV2
      end

      EKS["Amazon EKS control plane<br/>AWS-managed service"]
      NG["EKS managed Spot node group<br/>Worker nodes in private subnets"]
      EKS --- NG
      PRIV1 --- NG
      PRIV2 --- NG
    end

    JS -->|"kubectl / private EKS endpoint"| EKS
```

### Understand the traffic flow

- The Jump Server runs in the existing public subnet.
- The Jump Server is accessed using SSM; SSH inbound access is not required for the current SSM-only design.
- The EKS worker nodes run in private subnets.
- The private subnets use the NAT Gateway for supported outbound internet access, such as retrieving external container images.
- The EKS control plane is an AWS-managed service. It is not the same thing as the worker nodes.
- The EKS cluster has private and public API endpoint access enabled in this lab configuration. The public endpoint is restricted by `eks_public_access_cidrs`.
- When running `kubectl` from the Jump Server, use the private endpoint path from inside the VPC.

### Resource ownership

| Resource | Owner |
|---|---|
| VPC | Repository 01 — Jump Server |
| Existing public subnet | Repository 01 — Jump Server |
| Internet Gateway | Repository 01 — Jump Server |
| Public route table and route | Repository 01 — Jump Server |
| Jump Server EC2, security group, SSM role/profile | Repository 01 — Jump Server |
| Two private subnets | Repository 02 — EKS |
| NAT Gateway and Elastic IP | Repository 02 — EKS |
| Private route table and associations | Repository 02 — EKS |
| EKS cluster and cluster IAM role | Repository 02 — EKS |
| EKS managed Spot node group and worker IAM role | Repository 02 — EKS |
| OIDC provider | Repository 02 — EKS |
| EKS managed add-ons | Repository 02 — EKS |
| EBS CSI IAM role and policy | Repository 02 — EKS |
| EKS discovery tags on the existing public subnet | Managed by Repository 02 |

**Ownership rule:** Repository 02 reads the existing VPC and public subnet. It must not create, replace, or destroy them. Always destroy the EKS stack before destroying the Jump Server stack.

---

## 4. Current lab configuration

The following values describe the last recorded lab setup. They are **reference values only**, not permanent identifiers. After a full lab teardown and rebuild, VPC IDs, subnet IDs, Internet Gateway IDs, route table IDs, EC2 instance IDs, private IPs, and public IPs may change. Always retrieve the new values from Repository 01 outputs and live AWS queries before configuring EKS. Do not copy old resource IDs blindly.

| Setting | Current value |
|---|---|
| AWS account | `536202634942` |
| AWS Region | `ap-south-1` |
| Existing VPC ID | `vpc-08fa59cffde6d642d` |
| Existing VPC CIDR | `10.0.0.0/16` |
| Existing public subnet ID | `subnet-025c0265939dd09ba` |
| Existing public subnet CIDR | `10.0.1.0/24` |
| Existing public subnet AZ | `ap-south-1a` |
| Jump Server instance ID | `i-0c32625086ef1137c` |
| Jump Server private IP | `10.0.1.89` |
| Jump Server IAM role | `my-devops-lab-learning-ec2-ssm-role` |
| EKS project name | `my-devops-lab` |
| Environment | `learning` |
| EKS cluster name | `my-devops-lab-eks` |
| EKS Kubernetes version | `1.36` |
| Private subnet 1 | `10.0.2.0/24` — `ap-south-1a` |
| Private subnet 2 | `10.0.3.0/24` — `ap-south-1b` |
| Worker capacity | 2 desired, 2 minimum, 3 maximum |
| Worker instance types | `t3.medium`, `t3a.medium` |
| Worker capacity type | Spot |
| Worker root volume | 20 GiB |

The current public API allowlist was configured as `49.36.50.127/32` during the previous setup. **Do not assume this address is still current.** Recheck the public IP from the machine that will access the public EKS API.

---

## 5. Prerequisites

Before starting, make sure you have:

- Access to the AWS account and Region used by the lab.
- GitHub access to both repositories.
- WSL Ubuntu on your local workstation.
- AWS CLI configured locally for deploying the Jump Server.
- Repository 01 deployed and its Jump Server in SSM Online state.
- Permission to start an SSM session.
- Terraform, AWS CLI v2, Git, and `kubectl` available on the Jump Server.
- Two unused, non-overlapping private subnet CIDR ranges inside the existing VPC.
- Two suitable Availability Zones in the selected Region.
- An approved IAM identity with the permissions required to provision the EKS stack.
- Access to the existing Terraform state bucket.

Do not proceed if the EKS provisioning identity or backend access is not ready.

---

## 6. Step 1 — Deploy the Jump Server (Repository 01)

Do this on your **local WSL Ubuntu workstation**, not from this EKS repository.

The local repository path used in the lab is:

```bash
cd ~/112126/aws-devops-jump-server-automation
```

Use Repository 01's canonical deployment orchestrator:

```bash
./scripts/rebuild-jump-server.sh
```

This is the intended workflow for the Jump Server project. It runs the project's Terraform and Ansible automation. Do not replace it with an unrelated manual Terraform workflow.

Wait for the deployment and Ansible run to complete successfully. Confirm that the EC2 instance is registered with Systems Manager.

The current lab Jump Server was configured with tools including AWS CLI, Terraform, Docker, Docker Compose, `kubectl`, Helm, and `eksctl`. Verify installed versions on the actual instance rather than assuming they are unchanged.

### Connect using SSM

From your local workstation:

```bash
aws sts get-caller-identity
aws ssm start-session \
  --target <CURRENT_JUMP_SERVER_INSTANCE_ID> \
  --region ap-south-1
```

Get the current instance ID from Repository 01's Terraform outputs or the EC2 console/CLI. Never assume the previous instance ID is still valid after recreation.

Inside the Jump Server session, verify the machine and AWS identity:

```bash
hostname
aws --version
aws sts get-caller-identity
```

The identity returned by `get-caller-identity` is important. Continue to the IAM section below before attempting EKS provisioning.

---

## 7. Step 2 — Confirm EKS provisioning permissions

The current Jump Server EC2 role is:

```text
my-devops-lab-learning-ec2-ssm-role
```

It has `AmazonSSMManagedInstanceCore` for Systems Manager connectivity. That policy does **not** automatically grant all permissions needed to create VPC networking, EKS, IAM roles and policies, OIDC resources, add-ons, and node groups.

### Required approach

Use an approved, dedicated EKS provisioning role with permissions scoped to the resources and actions required by this Terraform project. Where appropriate, allow the Jump Server's instance role to assume that provisioning role.

The exact IAM policy must be designed and approved for the account's security requirements. Do not blindly attach broad administrator permissions as a permanent solution.

After the approved role-assumption configuration is in place, configure the AWS CLI on the Jump Server to use that role and verify:

```bash
aws sts get-caller-identity
```

The returned account and assumed-role identity must be the intended EKS provisioning identity.

**Stop here if the identity is still only the SSM instance role and does not have EKS provisioning permissions.**

Do not put long-lived IAM user access keys in shell history, `.env` files, Terraform variables, Git, or on the Jump Server.

---

## 8. Step 3 — Inspect the existing VPC and subnet ranges

Run these commands from the Jump Server using the approved AWS identity.

```bash
aws ec2 describe-vpcs \
  --vpc-ids vpc-08fa59cffde6d642d \
  --region ap-south-1
```

List all subnets in the VPC:

```bash
aws ec2 describe-subnets \
  --filters Name=vpc-id,Values=vpc-08fa59cffde6d642d \
  --region ap-south-1 \
  --query 'Subnets[*].[SubnetId,CidrBlock,AvailabilityZone,State]' \
  --output table
```

Confirm all of the following:

1. The VPC ID and CIDR match the intended Jump Server VPC.
2. The existing public subnet is the expected subnet.
3. `10.0.2.0/24` and `10.0.3.0/24` are not already allocated.
4. The two private CIDRs do not overlap with any existing subnet.
5. The selected Availability Zones are available in the Region.
6. The public subnet has a route to the existing Internet Gateway.

The NAT Gateway for this lab is created in the existing public subnet. That subnet therefore needs a working route to the Internet Gateway.

Never select subnet CIDRs based only on this README. The live VPC is the source of truth.

---

## 9. Step 4 — Reuse the existing Terraform S3 backend

**Do not create a new S3 bucket for this project.** The lab already has an existing Terraform backend bucket.

Current backend configuration:

| Setting | Value |
|---|---|
| Bucket | `payment-platform-tfstate-536202634942-ap-south-1` |
| Region | `ap-south-1` |
| State key | `project_eks_cluster/terraform.tfstate` |
| Encryption | Enabled |
| Versioning | Enabled |
| State locking | `use_lockfile = true` |

This bucket is separate from the Jump Server Ansible transfer bucket:

```text
afzal-jump-server-ansible-transfer-20261121
```

Do not confuse these two buckets. The Ansible transfer bucket is not the Terraform backend for this EKS repository.

### Prepare the backend file

On the Jump Server, after cloning this repository:

```bash
cp backend.hcl.example backend.hcl
```

The backend configuration should contain the existing bucket, state key, Region, encryption, and lockfile setting. A typical `backend.hcl` for this project is:

```hcl
bucket       = "payment-platform-tfstate-536202634942-ap-south-1"
key          = "project_eks_cluster/terraform.tfstate"
region       = "ap-south-1"
encrypt      = true
use_lockfile = true
```

Check the actual `backend.hcl.example` in this repository and preserve its expected settings.

The bucket has already been verified as existing, with versioning and public-access blocking enabled. Do not delete it during project cleanup. Keep its state object and version history.

The AWS identity used by Terraform must have the required S3 permissions for this state key and the required lockfile operations. Follow your organization's least-privilege policy.

---

## 10. Step 5 — Clone Repository 02 on the Jump Server

Run these commands **inside the SSM session on the Jump Server**:

```bash
mkdir -p ~/devops-projects
cd ~/devops-projects

git clone https://github.com/mohdafzalalbd/project_eks_cluster.git
cd project_eks_cluster
```

Confirm that you are in the correct repository:

```bash
pwd
git remote -v
ls -la
```

Prepare the local configuration files:

```bash
cp backend.hcl.example backend.hcl
cp terraform.tfvars.example terraform.tfvars
```

Edit the files using an editor available on the Jump Server, for example:

```bash
nano backend.hcl
nano terraform.tfvars
```

### Configure `terraform.tfvars`

Use the actual values from the live Jump Server VPC. The current lab values are:

```hcl
project_name = "my-devops-lab"
environment  = "learning"
aws_region   = "ap-south-1"

vpc_id            = "vpc-08fa59cffde6d642d"
public_subnet_id  = "subnet-025c0265939dd09ba"

cluster_name = "my-devops-lab-eks"
eks_version  = "1.36"

eks_public_access_cidrs = ["YOUR_CURRENT_PUBLIC_IP/32"]
```

This is an illustrative subset of the current lab variables. Keep all other required variables from `terraform.tfvars.example`, including the private subnet CIDRs, Availability Zones, and node group settings. Do not delete required variables.

Replace `YOUR_CURRENT_PUBLIC_IP/32` with the current public IPv4 address of the workstation that needs public EKS API access. The Jump Server can access the private endpoint from inside the VPC. If your workstation's public IP changes, update the allowlist before relying on public endpoint access.

Keep these files local and private:

- `backend.hcl`
- `terraform.tfvars`
- Terraform state files
- Terraform plan files

They must not be committed to Git.

---

## 11. Step 6 — Initialize, format, validate, and plan

Run from the EKS repository directory on the Jump Server.

### Initialize the existing backend

```bash
terraform init -backend-config=backend.hcl
```

Terraform should initialize the S3 backend using the existing bucket and this repository's state key.

Do not change the state key to another project's key. Do not point this repository at the Jump Server Terraform state.

### Format and validate

```bash
terraform fmt -recursive
terraform validate
```

Resolve any validation errors before continuing.

### Generate a fresh plan

```bash
terraform plan -out=tfplan
```

Generate this plan on the Jump Server after cloning the current repository. Do not copy or reuse an old plan generated on another machine or from an earlier version of the code.

### Review the plan carefully

The expected initial plan from the earlier local review was:

```text
Plan: 25 to add, 0 to change, 0 to destroy.
```

This is a historical reference, **not a guarantee**. The live plan may differ because AWS state, provider behavior, or repository code may have changed.

The plan should create the EKS-owned resources, such as:

- Two private subnets.
- NAT Gateway and Elastic IP.
- Private route table and associations.
- EKS cluster and its IAM role.
- EKS managed node group and worker IAM resources.
- OIDC provider.
- EKS managed add-ons.
- EBS CSI IAM integration.
- Required EKS discovery tags on the existing public subnet.

The plan must **not** create, replace, or destroy:

- The existing VPC.
- The existing public subnet.
- The existing Internet Gateway.
- The Jump Server EC2 instance.
- The Jump Server security group or SSM role/profile.

The EKS project manages specific discovery tag keys on the existing public subnet. During EKS cleanup, Terraform may remove the tag keys it manages. This does not mean it owns or destroys the subnet.

If the plan proposes unexpected changes to foundational networking or Jump Server resources, stop and investigate. Do not apply a plan you do not understand.

---

## 12. Step 7 — Deploy the EKS infrastructure

Only after confirming all of the following:

- The AWS identity is the approved EKS provisioning role.
- The backend is the existing EKS state key.
- The VPC and subnet IDs are correct.
- Private subnet CIDRs are unused and non-overlapping.
- The EKS version is supported in the selected Region.
- The public API CIDR allowlist is correct.
- The Terraform plan has been reviewed and contains no unexpected changes.

Apply the saved plan:

```bash
terraform apply tfplan
```

Terraform will create the EKS infrastructure. Cluster and node group provisioning can take several minutes.

If the plan becomes stale or Terraform reports that it cannot apply it, generate and review a new plan. Do not blindly retry an old plan.

---

## 13. Step 8 — Configure kubectl and verify the cluster

After Terraform completes successfully, configure kubeconfig from the Jump Server:

```bash
aws eks update-kubeconfig \
  --name my-devops-lab-eks \
  --region ap-south-1
```

Check cluster access:

```bash
kubectl cluster-info
kubectl get nodes -o wide
kubectl get pods -A
kubectl get svc -A
```

Check the node group:

```bash
aws eks list-nodegroups \
  --cluster-name my-devops-lab-eks \
  --region ap-south-1
```

Check the managed add-ons:

```bash
aws eks list-addons \
  --cluster-name my-devops-lab-eks \
  --region ap-south-1
```

Check Terraform outputs:

```bash
terraform output
```

A healthy cluster should show the expected worker nodes in `Ready` state. If nodes do not join, troubleshoot IAM, node group health, private subnet routing, NAT connectivity, DNS, and security group rules before deploying applications.

---

## 14. Step 9 — Verify EKS add-ons and EBS CSI

The lab configures EKS managed add-ons, including:

- VPC CNI.
- CoreDNS.
- kube-proxy.
- AWS EBS CSI driver.

List add-ons:

```bash
aws eks list-addons \
  --cluster-name my-devops-lab-eks \
  --region ap-south-1
```

Inspect the EBS CSI add-on:

```bash
aws eks describe-addon \
  --cluster-name my-devops-lab-eks \
  --addon-name aws-ebs-csi-driver \
  --region ap-south-1
```

Check the CSI pods:

```bash
kubectl get pods -n kube-system | grep ebs-csi
```

The EBS CSI driver uses its dedicated IAM integration through the cluster OIDC provider. Verify the IAM role and add-on health if volume provisioning fails.

When testing a PersistentVolumeClaim, verify that it becomes `Bound` and that the expected EBS volume is provisioned. Remember that EBS volumes incur charges while they exist.

---

## 15. Step 10 — Kubernetes practice exercises

Once the cluster is healthy, use it for hands-on practice.

### Exercise 1 — Deploy an application

```bash
kubectl create deployment nginx --image=nginx
kubectl get deployments
kubectl get pods -o wide
```

### Exercise 2 — Scale the deployment

```bash
kubectl scale deployment nginx --replicas=3
kubectl get pods -o wide
```

Observe how Kubernetes schedules pods across available worker nodes.

### Exercise 3 — Expose the application internally

```bash
kubectl expose deployment nginx \
  --port=80 \
  --target-port=80 \
  --type=ClusterIP

kubectl get svc nginx
```

### Exercise 4 — Inspect and troubleshoot

```bash
kubectl describe deployment nginx
kubectl describe pods
kubectl get events --sort-by=.metadata.creationTimestamp
kubectl logs deployment/nginx
```

### Exercise 5 — Clean up the practice workload

```bash
kubectl delete service nginx
kubectl delete deployment nginx
```

Further learning ideas:

- Deploy an application using YAML manifests.
- Configure readiness and liveness probes.
- Practise ConfigMaps and Secrets.
- Deploy an application with resource requests and limits.
- Practise rolling updates and rollbacks.
- Test pod rescheduling after a worker node interruption.
- Deploy a PersistentVolumeClaim and understand EBS provisioning.
- Explore Helm charts and Kubernetes namespaces.

Clean up any Kubernetes `Service` of type `LoadBalancer` and persistent storage resources when finished. Such resources can create separately billable AWS infrastructure.

---

## 16. Cost and availability considerations

This lab is designed to reduce learning costs, not to provide production-grade availability.

| Component | Cost / operational consideration |
|---|---|
| EKS control plane | Has an hourly charge while the cluster exists. |
| NAT Gateway | Has hourly and data-processing charges. |
| Elastic IP | May incur charges depending on AWS public IPv4 billing rules and usage. |
| Spot worker nodes | Usually reduce compute cost, but can be interrupted by AWS. |
| EBS volumes | Continue to incur charges while provisioned. |
| Load Balancers | Kubernetes `LoadBalancer` services can create billable AWS load balancers. |
| CloudWatch | Log ingestion, storage, and metrics can add costs. |
| Jump Server | Continues to incur EC2 and related charges while running. |

### Important architecture trade-offs

- This lab uses one NAT Gateway for the two private subnets to reduce cost.
- A single NAT Gateway is a single point of failure for outbound connectivity and is not a multi-AZ highly available design.
- Spot capacity can be interrupted. It is suitable for learning and cost-conscious workloads, but workloads must tolerate interruption.
- Production environments may require NAT Gateways per AZ, more resilient capacity choices, stronger monitoring, backup policies, and additional security controls.
- Control-plane logging is disabled by default in the current lab configuration. Enable and budget for it when practising observability.

Check AWS billing and Cost Explorer during and after every lab session. Destroy resources when they are no longer needed.

---

## 17. Safe cleanup — destroy EKS without destroying the Jump Server

When you finish a practice session but want to keep the Jump Server for later, destroy only the EKS stack.

### Step 1 — Delete Kubernetes resources that create AWS resources

Before Terraform destroy, remove application resources that may have created AWS load balancers or persistent volumes.

For example:

```bash
kubectl get svc -A
kubectl get pvc -A
```

Delete the relevant application services and workloads using the manifests or commands used to create them. Follow the appropriate storage-retention procedure for any persistent data you need to keep.

### Step 2 — Review the EKS destroy plan

From the EKS repository on the Jump Server:

```bash
terraform plan -destroy
```

Review the plan. It should remove only resources owned by the EKS Terraform state.

It must not destroy the existing VPC, public subnet, Internet Gateway, or Jump Server.

### Step 3 — Destroy the EKS stack

After reviewing the destroy plan:

```bash
terraform destroy
```

Read the proposed actions and confirm only when the resources and scope are correct.

### Step 4 — Verify cleanup

Check AWS and Terraform to confirm that the EKS-owned resources have been removed:

- EKS cluster.
- Managed node group and worker EC2 instances.
- EKS managed add-ons.
- NAT Gateway.
- NAT Elastic IP.
- EKS private subnets.
- Private route table and associations.
- EKS IAM roles and policies managed by this state.
- OIDC provider managed by this state.

The existing VPC, public subnet, Internet Gateway, and Jump Server must remain.

The EKS Terraform state and S3 backend bucket are intentionally preserved. Keeping the state allows Terraform to manage the lifecycle correctly when you recreate the EKS environment.

### Step 5 — Recreate EKS later

When you want to practise again:

1. Start an SSM session to the existing Jump Server.
2. Go to the cloned EKS repository.
3. Confirm the backend and variables are correct.
4. Confirm the approved EKS provisioning identity.
5. Run `terraform init` if needed.
6. Run `terraform plan`.
7. Review the plan.
8. Run `terraform apply`.

Do not delete the S3 backend bucket or the EKS state object to reset the lab.

---

## 18. Full lab shutdown — destroy EKS first, then Jump Server

If you are finished with the entire lab and want to stop the Jump Server charges too:

1. Destroy the EKS stack using the procedure above.
2. Verify EKS-owned resources are removed.
3. Exit the SSM session.
4. Go to the local Jump Server repository on WSL.
5. Follow **that repository's documented destroy workflow** to remove its resources.
6. Verify the Jump Server, public networking, and VPC resources are removed as intended.

Repository 01 owns the VPC, public subnet, Internet Gateway, public route table, Jump Server, security group, and SSM role/profile. Only Repository 01 should destroy those foundational resources.

Do not guess a destroy script name. Read and follow the actual destroy instructions in Repository 01.

**Never destroy the Jump Server/VPC first while the EKS stack still depends on that VPC.**

### Preserve these S3 buckets

Do not delete these buckets as part of the normal EKS or Jump Server cleanup:

```text
payment-platform-tfstate-536202634942-ap-south-1
afzal-jump-server-ansible-transfer-20261121
```

The Terraform backend bucket contains state and version history. The Ansible transfer bucket is a separate Jump Server automation dependency. Only remove either bucket through a separately reviewed storage-retirement process after confirming no project depends on it.

---

## 19. Rebuild the entire lab after a full cleanup

Use this procedure when **both the EKS stack and the Jump Server stack have been destroyed** and you want to build the lab again from scratch.

The important idea is:

- Repository 01 creates a new foundational network and Jump Server.
- The new VPC and subnet resource IDs may be different from the previous deployment.
- Repository 02 must be configured with the **new** VPC and public subnet IDs before running its Terraform plan.
- The EKS Terraform backend bucket and state key remain the same. Do not delete or recreate the backend bucket or manually delete the state object.

### What may change after rebuilding Repository 01?

| Value | What to do after recreation |
|---|---|
| VPC ID | Retrieve the new ID and update `vpc_id` in `terraform.tfvars`. |
| VPC CIDR | Verify the new CIDR. Private subnet CIDRs must fit inside it and must not overlap existing subnets. |
| Public subnet ID | Retrieve the new ID and update `public_subnet_id` in `terraform.tfvars`. |
| Public subnet CIDR and AZ | Recheck them. Confirm the public subnet has a working route to the new/existing IGW. |
| Internet Gateway ID | Usually changes. Repository 02 should discover the attached IGW through `data.tf`; do not hardcode its ID. |
| Public route table ID | May change. Verify the public subnet's route to the IGW. Repository 02 should not own this route table. |
| Jump Server EC2 instance ID | Retrieve the new ID for the next SSM session. |
| Jump Server private/public IP | May change. Do not use an old address in scripts or allowlists. |
| Jump Server IAM role | The role name may remain the same if Repository 01 config is unchanged, but verify the actual instance identity and permissions. |
| EKS public API allowlist | Recheck the public IP of the workstation that will connect to the public EKS API. This is not the Jump Server public IP. |
| Private subnet CIDRs | Can remain the same only if they fit in the rebuilt VPC and are unused. Otherwise update the two CIDR variables. |
| EKS cluster name/version and worker settings | Can remain the same if you want the same EKS configuration and the version remains supported. |
| S3 backend bucket and key | Keep unchanged. Reuse the existing EKS state backend. |

### Step A — Recreate Repository 01

On the local WSL workstation:

```bash
cd ~/112126/aws-devops-jump-server-automation
./scripts/rebuild-jump-server.sh
```

Wait for Terraform and Ansible to complete successfully. Confirm the new Jump Server is Online in Systems Manager.

### Step B — Retrieve the new foundational resource IDs

Use Repository 01's Terraform working directory and its documented output workflow. The following output names were used in the previous lab; verify that they exist in the current root module:

```bash
terraform output -raw vpc_id
terraform output -raw public_subnet_id
terraform output -raw jump_server_instance_id
```

Record the returned values for this new deployment. If an output is not exposed, retrieve the resource ID from the corresponding Terraform output/state or AWS CLI query. Do not guess IDs.

Also inspect the new VPC and all its subnets:

```bash
aws ec2 describe-vpcs \
  --region ap-south-1 \
  --query 'Vpcs[*].[VpcId,CidrBlock,State]' \
  --output table

aws ec2 describe-subnets \
  --filters Name=vpc-id,Values=<NEW_VPC_ID> \
  --region ap-south-1 \
  --query 'Subnets[*].[SubnetId,CidrBlock,AvailabilityZone,State]' \
  --output table
```

Confirm the new public subnet is attached to the intended VPC and its route table sends internet-bound traffic to the Internet Gateway.

### Step C — Connect to the new Jump Server

From local WSL:

```bash
aws sts get-caller-identity

aws ssm start-session \
  --target <NEW_JUMP_SERVER_INSTANCE_ID> \
  --region ap-south-1
```

Inside the SSM session:

```bash
aws sts get-caller-identity
```

Confirm the AWS account and region. Then configure or assume the approved EKS provisioning role as described in Section 7. The SSM instance role alone is not sufficient unless it has separately been granted the required provisioning permissions.

### Step D — Clone or update Repository 02

On the new Jump Server:

```bash
mkdir -p ~/devops-projects
cd ~/devops-projects

git clone https://github.com/mohdafzalalbd/project_eks_cluster.git
cd project_eks_cluster
```

If the repository already exists on this Jump Server, update it deliberately:

```bash
cd ~/devops-projects/project_eks_cluster
git status --short
git pull
```

Do not overwrite local work without reviewing `git status`.

### Step E — Recreate local configuration files

The repository examples are templates. They are not the active environment configuration.

```bash
cp backend.hcl.example backend.hcl
cp terraform.tfvars.example terraform.tfvars
```

If the files already exist, inspect them instead of blindly overwriting them.

#### Update `backend.hcl`

Keep the existing EKS backend values unchanged:

```hcl
bucket       = "payment-platform-tfstate-536202634942-ap-south-1"
key          = "project_eks_cluster/terraform.tfstate"
region       = "ap-south-1"
encrypt      = true
use_lockfile = true
```

Do not change the key to the Jump Server project's state key. Do not create a new bucket.

#### Update `terraform.tfvars`

At minimum, verify/update these inputs using the new deployment's actual values:

```hcl
aws_region       = "ap-south-1"
vpc_id           = "<NEW_VPC_ID>"
public_subnet_id = "<NEW_PUBLIC_SUBNET_ID>"

private_subnet_1a_cidr = "10.0.2.0/24"
private_subnet_1b_cidr = "10.0.3.0/24"

az_1a = "ap-south-1a"
az_1b = "ap-south-1b"

eks_public_access_cidrs = ["<CURRENT_WORKSTATION_PUBLIC_IP>/32"]
```

Keep all other required variables from `terraform.tfvars.example`, including project name, environment, cluster name, Kubernetes version, and node group settings.

The example private CIDRs and AZs can be reused only if:

1. They are within the rebuilt VPC CIDR.
2. They do not overlap any existing subnet.
3. Both AZs are available in the selected Region.
4. The public subnet and private subnet design is valid for the intended EKS deployment.

The value in `eks_public_access_cidrs` is the trusted **client workstation's** public IP when using the public EKS API endpoint. It is not the Jump Server's public IP. If you use only the private EKS endpoint from the Jump Server, ensure the private endpoint and VPC network path are available.

### Step F — Verify data discovery and IAM before Terraform

Repository 02 should read the existing VPC, public subnet, and attached Internet Gateway using the data sources in `data.tf`. The IDs supplied in `terraform.tfvars` must refer to the new deployment.

Verify the AWS identity:

```bash
aws sts get-caller-identity
```

Verify the supplied IDs exist in the selected account and Region:

```bash
aws ec2 describe-vpcs \
  --vpc-ids <NEW_VPC_ID> \
  --region ap-south-1

aws ec2 describe-subnets \
  --subnet-ids <NEW_PUBLIC_SUBNET_ID> \
  --region ap-south-1
```

If the data sources cannot find the VPC, subnet, or attached Internet Gateway, stop and correct the inputs or network deployment. Do not work around a discovery error by hardcoding an old resource ID elsewhere in the Terraform code.

### Step G — Initialize and generate a completely fresh plan

```bash
terraform init -backend-config=backend.hcl
terraform fmt -check -recursive
terraform validate
terraform plan -out=tfplan
```

Review the entire plan before applying.

For a fresh EKS deployment after a successful destroy, the plan should create the EKS-owned resources in the **new** VPC. It must not create or destroy the VPC, public subnet, Internet Gateway, or Jump Server.

The exact resource count is not fixed. Do not rely on an old `25 to add` plan count. Review resource names, IDs, subnet placement, IAM changes, and all create/update/destroy actions.

Only after the plan is understood and approved:

```bash
terraform apply tfplan
```

### Step H — Verify the new EKS deployment

```bash
aws eks update-kubeconfig \
  --name <EKS_CLUSTER_NAME> \
  --region ap-south-1

kubectl get nodes -o wide
kubectl get pods -A
kubectl get svc -A
```

The cluster name can remain the same if that is the intended configuration. The underlying VPC and subnet IDs will be the new ones.

### Quick rule: what must be refreshed every full rebuild?

1. New Jump Server instance ID for SSM.
2. New VPC ID in `terraform.tfvars`.
3. New public subnet ID in `terraform.tfvars`.
4. VPC CIDR, existing subnet inventory, private CIDR availability, and AZ selection.
5. Current workstation public IP in `eks_public_access_cidrs`, if public endpoint access is required.
6. AWS identity and EKS provisioning-role permissions.

Keep the EKS backend bucket/key and the repository's Terraform code unchanged unless the architecture itself is intentionally being changed.

---

## 20. Troubleshooting

### Terraform reports AccessDenied

- Run `aws sts get-caller-identity`.
- Confirm that the intended EKS provisioning role is active.
- Confirm that the role has the required permissions for the resources being managed.
- Confirm S3 backend and lockfile permissions.
- Do not solve this by storing permanent IAM user keys on the Jump Server.

### Terraform cannot access the S3 backend

- Confirm the bucket name is exactly `payment-platform-tfstate-536202634942-ap-south-1`.
- Confirm Region `ap-south-1`.
- Confirm the state key is `project_eks_cluster/terraform.tfstate`.
- Confirm the active AWS identity can access the state and lockfile.
- Do not create a replacement bucket or point to another project's state.

### CIDR conflict

List all subnets in the VPC. Choose two unused, non-overlapping CIDR ranges inside the VPC CIDR. Update the variables and review a fresh plan.

### NAT Gateway creation or connectivity failure

- Confirm the public subnet is correct.
- Confirm its route table has a route to the existing Internet Gateway.
- Check Elastic IP and NAT Gateway quotas.
- Inspect the private route table and its default route to the NAT Gateway.

### EKS API timeout

- Check whether the cluster is active.
- Check the public endpoint CIDR allowlist if connecting through the public endpoint.
- Confirm the current public IP has not changed.
- From the Jump Server, verify connectivity through the private EKS endpoint and the required network path.

### Worker nodes fail to join

Inspect:

- Managed node group health and health issues.
- Worker node IAM role and required policies.
- Private subnet selection.
- Private route table and NAT connectivity.
- DNS resolution and relevant security group rules.
- EKS cluster and node group version compatibility.

### EBS PVC remains Pending

```bash
kubectl describe pvc <PVC_NAME>
kubectl get pods -n kube-system
kubectl get events -A --sort-by=.metadata.creationTimestamp
kubectl logs -n kube-system deployment/ebs-csi-controller
```

Check the EBS CSI add-on health, OIDC provider, service account role association, IAM permissions, and storage class configuration.

---

## 21. Git and repository hygiene

Commit source code and reusable examples, not local runtime files or secrets.

Expected files to keep under version control include:

- Terraform `.tf` source files.
- `.terraform.lock.hcl`.
- `README.md`.
- `backend.hcl.example`.
- `terraform.tfvars.example`.
- Relevant scripts and documentation.

Do not commit:

- `.terraform/`.
- `terraform.tfstate` or backup state files.
- `backend.hcl`.
- `terraform.tfvars`.
- `tfplan` or `*.tfplan`.
- AWS credentials, access keys, session tokens, or other secrets.

Before staging, inspect:

```bash
git status --short
git check-ignore -v tfplan
git diff --check
```

Review the staged changes before committing:

```bash
git add .gitignore '*.tf' .terraform.lock.hcl README.md \
  backend.hcl.example terraform.tfvars.example

git status --short
git diff --cached --check
git diff --cached --stat
```

If the repository contains additional source files that should be versioned, stage them deliberately after reviewing their contents. Do not use `git add .` until you have confirmed that no local secrets, state, plans, or generated files can be included.

---

## 22. Final lifecycle checklist

### Start a learning session

- [ ] If this is a full rebuild, retrieve the new VPC, public subnet, and Jump Server instance IDs.
- [ ] Update `terraform.tfvars` with the new VPC and public subnet IDs.
- [ ] Recheck private CIDR availability, AZs, and the workstation public IP allowlist.
- [ ] Deploy or confirm the Jump Server using Repository 01.
- [ ] Connect through SSM.
- [ ] Verify the AWS identity.
- [ ] Confirm the EKS provisioning role is configured.
- [ ] Clone or update Repository 02.
- [ ] Confirm backend and Terraform variables.
- [ ] Inspect the live VPC and subnet CIDRs.
- [ ] Run Terraform init, validate, and plan.
- [ ] Review the plan before applying.
- [ ] Deploy EKS and verify worker nodes.
- [ ] Practise Kubernetes.

### End a learning session but keep the Jump Server

- [ ] Remove Kubernetes resources that create billable AWS resources.
- [ ] Review the EKS destroy plan.
- [ ] Destroy the EKS stack.
- [ ] Verify EKS-owned resources are removed.
- [ ] Keep the EKS state bucket and state history.
- [ ] Keep the Jump Server only if you plan to use it again.

### Finish the entire lab

- [ ] Complete EKS cleanup first.
- [ ] Verify EKS resources are removed.
- [ ] Follow Repository 01's documented Jump Server destroy workflow.
- [ ] Verify foundational resources are removed.
- [ ] Preserve both S3 buckets unless a separately reviewed retirement process authorizes deletion.

---

## Final ownership principle

**Repository 01 creates and owns the foundational VPC and Jump Server. Repository 02 reuses that network and owns the EKS layer. Each repository must use its own Terraform state. Destroy EKS first; destroy the Jump Server and VPC only after EKS has been removed.**
