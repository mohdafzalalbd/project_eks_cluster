#!/bin/bash

# ============================================================
# scripts/setup.sh
# Kaam: Jump Server pe saare DevOps tools install karna
# Kaise use karo:
#   chmod +x scripts/setup.sh   ← pehle executable banao
#   ./scripts/setup.sh          ← phir run karo
# ============================================================

# --- SAFETY SETTINGS ---
set -e
# "set -e" matlab: koi bhi command fail ho toh script TURANT rok do
# Bina iske agar ek tool install fail ho, baaki bhi galat install honge
# Yeh ek safety net hai

set -o pipefail
# Agar pipe mein koi command fail ho toh woh bhi catch karo
# Example: "curl ... | tar ..." — agar curl fail ho toh bhi pakdo

# --- COLORS (output sundar dikhane ke liye) ---
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'
# NC = "No Color" — color reset karne ke liye
# Use: echo -e "${GREEN}Done!${NC}"

# --- HELPER FUNCTIONS ---
log_info() {
  echo -e "${GREEN}[INFO]${NC} $1"
  # $1 = function ko jo pehla argument diya
  # Example: log_info "Installing kubectl"
  # Output: [INFO] Installing kubectl
}

log_warn() {
  echo -e "${YELLOW}[WARN]${NC} $1"
}

log_error() {
  echo -e "${RED}[ERROR]${NC} $1"
}

# ============================================================
# STEP 1: SYSTEM UPDATE
# ============================================================
log_info "System update kar rahe hain..."

sudo apt-get update -y
# "apt-get update" = package list refresh karo (Ubuntu/Debian)
# "-y" = sab questions ka automatically "yes" answer do
# "sudo" = root permission se run karo

sudo apt-get install -y \
  curl \
  unzip \
  wget \
  git \
  jq \
  bash-completion
# curl   = URLs se files download karna
# unzip  = .zip files extract karna
# wget   = aur ek download tool
# git    = GitHub se clone karne ke liye
# jq     = JSON parse karne ka tool (AWS CLI output ke liye useful)
# bash-completion = tab autocomplete enable karna
# "\" = line continue karna — ek hi command hai, multiple lines mein

log_info "System update complete!"

# ============================================================
# STEP 2: AWS CLI v2
# ============================================================
log_info "AWS CLI install kar rahe hain..."

if command -v aws &> /dev/null; then
  # "command -v aws" = check karo ki aws already installed hai?
  # "&> /dev/null" = output ko hide karo (screen pe mat dikhao)
  log_warn "AWS CLI already installed hai: $(aws --version)"
  # Agar installed hai toh skip karo — dobara install mat karo
else
  curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" \
    -o "awscliv2.zip"
  # "-o awscliv2.zip" = downloaded file ka naam

  unzip awscliv2.zip
  # zip extract karo

  sudo ./aws/install
  # install script run karo

  rm -rf awscliv2.zip aws/
  # cleanup — downloaded files delete karo
  # "-rf" = force delete, recursively (folders bhi)

  log_info "AWS CLI installed: $(aws --version)"
fi
# "fi" = if block khatam

# ============================================================
# STEP 3: kubectl
# ============================================================
log_info "kubectl install kar rahe hain..."

if command -v kubectl &> /dev/null; then
  log_warn "kubectl already installed: $(kubectl version --client --short 2>/dev/null)"
else
  KUBECTL_VERSION="v1.36.0"
  # Variable define karo — baad mein ${KUBECTL_VERSION} se use karenge
  # Ek jagah version change karo — sab jagah update ho jaayega

  curl -LO \
    "https://dl.k8s.io/release/${KUBECTL_VERSION}/bin/linux/amd64/kubectl"
  # "-L" = redirects follow karo
  # "-O" = original filename se save karo
  # "${KUBECTL_VERSION}" = upar define kiya variable

  chmod +x kubectl
  # "+x" = executable permission do
  # Bina iske run nahi hoga

  sudo mv kubectl /usr/local/bin/
  # "/usr/local/bin/" = yahan rakho toh kahi se bhi run kar sakte ho
  # "mv" = move (rename bhi karta hai)

  log_info "kubectl installed: $(kubectl version --client --short 2>/dev/null)"
fi

# ============================================================
# STEP 4: kubeconfig setup (terraform apply ke baad)
# ============================================================
setup_kubeconfig() {
  # Yeh function terraform apply ke BAAD run karna
  # kubectl ko cluster se connect karta hai

  log_info "kubeconfig setup kar rahe hain..."

  aws eks update-kubeconfig \
    --name my-devops-lab-eks \
    --region ap-south-1
  # Yeh command ~/.kube/config file update karta hai
  # Iske baad kubectl automatically cluster se baat karega

  log_info "kubeconfig ready! Test karo: kubectl get nodes"
}

# Agar argument diya toh kubeconfig setup karo
# Usage: ./setup.sh kubeconfig
if [ "$1" == "kubeconfig" ]; then
  # "$1" = script ko pehla argument
  # Example: ./setup.sh kubeconfig
  setup_kubeconfig
fi

# ============================================================
# STEP 5: Helm (Kubernetes Package Manager)
# ============================================================
log_info "Helm install kar rahe hain..."

if command -v helm &> /dev/null; then
  log_warn "Helm already installed: $(helm version --short)"
else
  curl -fsSL \
    https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 \
    | bash
  # "-fsSL" = fail silently + silent + follow redirects
  # "| bash" = download hote hi script run karo
  # Helm ka official install script hai yeh

  log_info "Helm installed: $(helm version --short)"
fi

# ============================================================
# STEP 6: Terraform
# ============================================================
log_info "Terraform install kar rahe hain..."

if command -v terraform &> /dev/null; then
  log_warn "Terraform already installed: $(terraform version | head -1)"
  # "head -1" = sirf pehli line dikhao
else
  TERRAFORM_VERSION="1.10.1"

  curl -LO \
    "https://releases.hashicorp.com/terraform/${TERRAFORM_VERSION}/terraform_${TERRAFORM_VERSION}_linux_amd64.zip"
  # URL mein ${TERRAFORM_VERSION} do baar use hua
  # Result: terraform_1.10.1_linux_amd64.zip

  unzip "terraform_${TERRAFORM_VERSION}_linux_amd64.zip"

  sudo mv terraform /usr/local/bin/

  rm -f "terraform_${TERRAFORM_VERSION}_linux_amd64.zip"
  # "-f" = force delete, error mat do agar file nahi hai

  log_info "Terraform installed: $(terraform version | head -1)"
fi

# ============================================================
# STEP 7: kubectl AUTOCOMPLETE SETUP
# ============================================================
log_info "kubectl autocomplete setup kar rahe hain..."

kubectl completion bash | sudo tee /etc/bash_completion.d/kubectl > /dev/null
# "kubectl completion bash" = bash ke liye autocomplete script generate karo
# "| sudo tee /etc/bash_completion.d/kubectl" = us script ko file mein save karo
# "> /dev/null" = screen pe mat dikhao

echo 'alias k=kubectl' >> ~/.bashrc
# "alias k=kubectl" = ab sirf "k" likhne se kubectl chalega
# ">>" = file mein append karo (overwrite mat karo)
# "~/.bashrc" = har terminal open hone pe yeh file run hoti hai

echo 'complete -F __start_kubectl k' >> ~/.bashrc
# "k" alias ke liye bhi autocomplete enable karo

log_info "Autocomplete setup complete!"

# ============================================================
# STEP 8: VERIFY — Sab install hua ya nahi?
# ============================================================
log_info "============================================"
log_info "VERIFICATION — Installed Tools:"
log_info "============================================"

echo ""
echo "AWS CLI  : $(aws --version 2>&1)"
# "2>&1" = error output ko bhi normal output mein merge karo
echo "kubectl  : $(kubectl version --client --short 2>/dev/null)"
echo "Helm     : $(helm version --short)"
echo "Terraform: $(terraform version | head -1)"
echo "Git      : $(git --version)"
echo ""

log_info "============================================"
log_info "Setup COMPLETE! Ek baar logout/login karo"
log_info "ya 'source ~/.bashrc' run karo"
log_info "============================================"
# "source ~/.bashrc" = terminal restart kiye bina
# .bashrc changes apply karo (alias aur autocomplete ke liye)

