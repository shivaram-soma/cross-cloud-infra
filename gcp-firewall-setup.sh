#!/bin/bash
# =============================================================================
# GCP Firewall Rules Setup
# =============================================================================
# Run this ONCE after creating the VM.
# These rules live at the VPC network level (not per-VM like AWS Security Groups).
# They apply to all VMs tagged with the matching --target-tags value.
#
# Usage:
#   bash scripts/gcp-firewall-setup.sh YOUR_GCP_PROJECT_ID
# =============================================================================

set -euo pipefail

PROJECT_ID="${1:-$(gcloud config get-value project 2>/dev/null)}"

if [ -z "$PROJECT_ID" ]; then
    echo "ERROR: Pass your GCP project ID as the first argument:"
    echo "  bash scripts/gcp-firewall-setup.sh my-gcp-project-123"
    exit 1
fi

echo "Using GCP project: $PROJECT_ID"
gcloud config set project "$PROJECT_ID"

# ── Rule 1: Allow HTTP traffic on port 8080 to the pyserver VM ───────────────
echo ""
echo "[1/3] Creating firewall rule: allow-pyserver-http (port 8080)..."
gcloud compute firewall-rules create allow-pyserver-http \
    --project="$PROJECT_ID" \
    --direction=INGRESS \
    --priority=1000 \
    --network=default \
    --action=ALLOW \
    --rules=tcp:8080 \
    --source-ranges=0.0.0.0/0 \
    --target-tags=pyserver \
    --description="Allow inbound HTTP on port 8080 to pyserver-tagged VMs" \
    || echo "Rule already exists, skipping."

# ── Rule 2: Allow GCP Cloud Monitoring health check probes ───────────────────
# GCP uptime checks originate from these IP ranges — must be allowed explicitly
# if your firewall blocks all inbound traffic except specific rules.
# Source: https://cloud.google.com/monitoring/uptime-checks/ip-addresses
echo ""
echo "[2/3] Creating firewall rule: allow-gcp-health-checks..."
gcloud compute firewall-rules create allow-gcp-health-checks \
    --project="$PROJECT_ID" \
    --direction=INGRESS \
    --priority=1000 \
    --network=default \
    --action=ALLOW \
    --rules=tcp:8080 \
    --source-ranges=35.191.0.0/16,130.211.0.0/22,209.85.152.0/22,209.85.204.0/22 \
    --target-tags=pyserver \
    --description="Allow GCP health check probe IPs to reach pyserver" \
    || echo "Rule already exists, skipping."

# ── Rule 3: Allow SSH so you can log in ──────────────────────────────────────
echo ""
echo "[3/3] Verifying SSH firewall rule exists (usually default in GCP)..."
if gcloud compute firewall-rules describe default-allow-ssh \
       --project="$PROJECT_ID" > /dev/null 2>&1; then
    echo "default-allow-ssh already exists — OK."
else
    echo "Creating allow-ssh rule..."
    gcloud compute firewall-rules create allow-ssh \
        --project="$PROJECT_ID" \
        --direction=INGRESS \
        --priority=1000 \
        --network=default \
        --action=ALLOW \
        --rules=tcp:22 \
        --source-ranges=0.0.0.0/0 \
        --description="Allow SSH access"
fi

echo ""
echo "============================================="
echo "Firewall rules configured. Summary:"
gcloud compute firewall-rules list \
    --project="$PROJECT_ID" \
    --filter="targetTags:pyserver OR name:default-allow-ssh" \
    --format="table(name, direction, priority, allowed[].map().firewall_rule().list():label=ALLOW, sourceRanges.list():label=SRC_RANGES, targetTags.list():label=TAGS)"
echo "============================================="
echo ""
echo "Next: get the VM's external IP:"
echo "  gcloud compute instances list --project=$PROJECT_ID"
echo "Then test: curl http://EXTERNAL_IP:8080/health"
