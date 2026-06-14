#!/bin/bash
# =============================================================================
# GCP Cleanup — Delete all resources to stop billing
# =============================================================================
# Run this when you're done with the project or want to save costs.
# IMPORTANT: Screenshot all monitoring dashboards, uptime check results,
# and alert emails BEFORE running this — you can't get them back after.
#
# Usage:
#   bash scripts/gcp-cleanup.sh YOUR_PROJECT_ID
# =============================================================================

set -uo pipefail

PROJECT_ID="${1:-$(gcloud config get-value project 2>/dev/null)}"
ZONE="${2:-us-central1-a}"

if [ -z "$PROJECT_ID" ]; then
    echo "ERROR: Pass your GCP project ID:"
    echo "  bash scripts/gcp-cleanup.sh my-project-123"
    exit 1
fi

echo "============================================="
echo "GCP Cleanup"
echo "Project: $PROJECT_ID"
echo "Zone:    $ZONE"
echo "============================================="
echo ""
echo "WARNING: This will DELETE the following:"
echo "  - VM:            pyserver-vm"
echo "  - Firewall rule: allow-pyserver-http"
echo "  - Firewall rule: allow-gcp-health-checks"
echo ""
read -r -p "Type YES to continue: " CONFIRM
if [ "$CONFIRM" != "YES" ]; then
    echo "Aborted."
    exit 0
fi

echo ""
echo "[1/3] Deleting VM: pyserver-vm..."
gcloud compute instances delete pyserver-vm \
    --zone="$ZONE" \
    --project="$PROJECT_ID" \
    --quiet \
    && echo "VM deleted." \
    || echo "VM not found or already deleted."

echo ""
echo "[2/3] Deleting firewall rule: allow-pyserver-http..."
gcloud compute firewall-rules delete allow-pyserver-http \
    --project="$PROJECT_ID" \
    --quiet \
    && echo "Firewall rule deleted." \
    || echo "Rule not found or already deleted."

echo ""
echo "[3/3] Deleting firewall rule: allow-gcp-health-checks..."
gcloud compute firewall-rules delete allow-gcp-health-checks \
    --project="$PROJECT_ID" \
    --quiet \
    && echo "Firewall rule deleted." \
    || echo "Rule not found or already deleted."

echo ""
echo "============================================="
echo "Cleanup complete."
echo ""
echo "Manual steps still needed (in the console):"
echo "  1. Delete the uptime check:"
echo "     console.cloud.google.com/monitoring/uptime?project=$PROJECT_ID"
echo "  2. Delete the alerting policy:"
echo "     console.cloud.google.com/monitoring/alerting?project=$PROJECT_ID"
echo "  3. Keep GCP budget alerts active so you know if anything incurs cost."
echo "============================================="
