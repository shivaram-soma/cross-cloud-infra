#!/bin/bash
# =============================================================================
# Create the GCP Compute Engine VM
# =============================================================================
# Run this from your local machine (or Cloud Shell) with gcloud authenticated.
# Prerequisites:
#   gcloud auth login
#   gcloud auth application-default login
#   gcloud config set project YOUR_PROJECT_ID
#
# Usage:
#   bash scripts/gcp-create-vm.sh YOUR_GCP_PROJECT_ID
# =============================================================================

set -euo pipefail

PROJECT_ID="${1:-$(gcloud config get-value project 2>/dev/null)}"
ZONE="${2:-us-central1-a}"
VM_NAME="pyserver-vm"
MACHINE_TYPE="e2-micro"          # Free tier: 1 e2-micro per account in us-central1
IMAGE_FAMILY="ubuntu-2204-lts"
IMAGE_PROJECT="ubuntu-os-cloud"
STARTUP_SCRIPT="gcp/startup-script.sh"

if [ -z "$PROJECT_ID" ]; then
    echo "ERROR: Pass your GCP project ID:"
    echo "  bash scripts/gcp-create-vm.sh my-project-123"
    exit 1
fi

echo "Creating VM: $VM_NAME"
echo "Project:     $PROJECT_ID"
echo "Zone:        $ZONE"
echo "Machine:     $MACHINE_TYPE"
echo ""

# ── Enable required APIs ──────────────────────────────────────────────────────
echo "Enabling required APIs..."
gcloud services enable compute.googleapis.com --project="$PROJECT_ID"
gcloud services enable monitoring.googleapis.com --project="$PROJECT_ID"

# ── Create the VM ─────────────────────────────────────────────────────────────
echo "Creating VM instance..."
gcloud compute instances create "$VM_NAME" \
    --project="$PROJECT_ID" \
    --zone="$ZONE" \
    --machine-type="$MACHINE_TYPE" \
    --image-family="$IMAGE_FAMILY" \
    --image-project="$IMAGE_PROJECT" \
    --boot-disk-size=10GB \
    --boot-disk-type=pd-standard \
    --network-interface=network-tier=STANDARD,stack-type=IPV4_ONLY,subnet=default \
    --maintenance-policy=MIGRATE \
    --provisioning-model=STANDARD \
    --scopes=https://www.googleapis.com/auth/cloud-platform \
    --tags=pyserver \
    --metadata-from-file=startup-script="$STARTUP_SCRIPT" \
    --no-shielded-secure-boot

echo ""
echo "VM created. Applying firewall rules..."
bash scripts/gcp-firewall-setup.sh "$PROJECT_ID"

# ── Get the external IP ───────────────────────────────────────────────────────
echo ""
EXTERNAL_IP=$(gcloud compute instances describe "$VM_NAME" \
    --zone="$ZONE" \
    --project="$PROJECT_ID" \
    --format="get(networkInterfaces[0].accessConfigs[0].natIP)")

echo "============================================="
echo "VM is booting. Startup script will run now."
echo "External IP: $EXTERNAL_IP"
echo ""
echo "Wait ~2 minutes for startup script to finish, then:"
echo "  curl http://$EXTERNAL_IP:8080/"
echo "  curl http://$EXTERNAL_IP:8080/health"
echo "  curl http://$EXTERNAL_IP:8080/metrics"
echo ""
echo "Watch startup progress:"
echo "  gcloud compute ssh $VM_NAME --zone=$ZONE -- sudo tail -f /var/log/startup-script.log"
echo ""
echo "Check service status:"
echo "  gcloud compute ssh $VM_NAME --zone=$ZONE -- sudo systemctl status pyserver"
echo "  gcloud compute ssh $VM_NAME --zone=$ZONE -- sudo journalctl -u pyserver -f"
echo "============================================="
echo ""
echo "NEXT STEP: Set up Cloud Monitoring uptime check:"
echo "  console.cloud.google.com → Monitoring → Uptime checks → Create"
echo "  Target: HTTP  Host: $EXTERNAL_IP  Port: 8080  Path: /health"
