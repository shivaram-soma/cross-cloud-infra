#!/bin/bash
# =============================================================================
# GCP Cloud Monitoring — Uptime Check + Alerting Policy + Notification Channel
# =============================================================================
# Sets up:
#   1. An email notification channel (where alerts go)
#   2. An uptime check that probes /health every 60 seconds
#   3. An alerting policy that fires if uptime check fails for 5 minutes
#
# Usage:
#   bash scripts/gcp-monitoring-setup.sh YOUR_PROJECT_ID VM_EXTERNAL_IP YOUR_EMAIL
#
# Note: The monitoring API cannot fully create uptime checks via CLI in all
#       versions of gcloud. This script creates what it can via CLI and
#       prints exact console.cloud.google.com steps for the rest.
# =============================================================================

set -euo pipefail

PROJECT_ID="${1:?Usage: $0 PROJECT_ID VM_IP EMAIL}"
VM_IP="${2:?Usage: $0 PROJECT_ID VM_IP EMAIL}"
EMAIL="${3:?Usage: $0 PROJECT_ID VM_IP EMAIL}"

gcloud config set project "$PROJECT_ID"

echo "============================================="
echo "Setting up GCP Cloud Monitoring"
echo "Project: $PROJECT_ID"
echo "VM IP:   $VM_IP"
echo "Email:   $EMAIL"
echo "============================================="

# ── Enable Monitoring API ─────────────────────────────────────────────────────
echo ""
echo "[Step 1] Enabling monitoring API..."
gcloud services enable monitoring.googleapis.com --project="$PROJECT_ID"

# ── Create Email Notification Channel ────────────────────────────────────────
echo ""
echo "[Step 2] Creating email notification channel for: $EMAIL"

# Write notification channel JSON
cat > /tmp/notification-channel.json << EOF
{
  "type": "email",
  "displayName": "Shiva Ram Alert Email",
  "description": "Uptime alert notifications",
  "labels": {
    "email_address": "$EMAIL"
  },
  "enabled": true
}
EOF

CHANNEL_OUTPUT=$(gcloud alpha monitoring channels create \
    --channel-content-from-file=/tmp/notification-channel.json \
    --project="$PROJECT_ID" \
    --format="value(name)" 2>/dev/null) || {
    echo "NOTE: gcloud monitoring channels CLI requires alpha component."
    echo "If the above failed, complete Step 2 in the console instead:"
    echo "  console.cloud.google.com → Monitoring → Alerting → Edit notification channels"
    echo "  → Add → Email → enter $EMAIL → Save"
    echo ""
    CHANNEL_OUTPUT=""
}

if [ -n "$CHANNEL_OUTPUT" ]; then
    echo "Notification channel created: $CHANNEL_OUTPUT"
fi

# ── Print Uptime Check setup instructions ────────────────────────────────────
# The gcloud CLI does not fully support creating uptime checks in all SDK
# versions. The console path is simple and takes under 2 minutes.
echo ""
echo "============================================="
echo "[Step 3] Create the Uptime Check (console — 2 minutes):"
echo "============================================="
echo ""
echo "  1. Open: console.cloud.google.com/monitoring/uptime?project=$PROJECT_ID"
echo "  2. Click '+ CREATE UPTIME CHECK'"
echo "  3. Fill in:"
echo "       Title:    pyserver-health-check"
echo "       Protocol: HTTP"
echo "       Resource: URL"
echo "       Hostname: $VM_IP"
echo "       Port:     8080"
echo "       Path:     /health"
echo "       Check frequency: 1 minute"
echo "  4. Click 'Continue'"
echo "  5. In Response validation:"
echo "       Response content must contain: healthy"
echo "  6. Click 'Continue' → 'Create'"
echo ""
echo "============================================="
echo "[Step 4] Create the Alerting Policy (console — 2 minutes):"
echo "============================================="
echo ""
echo "  1. Open: console.cloud.google.com/monitoring/alerting?project=$PROJECT_ID"
echo "  2. Click '+ CREATE POLICY'"
echo "  3. Click 'Add condition'"
echo "  4. Select metric:"
echo "       Resource: Cloud Monitoring Uptime Check URL"
echo "       Metric:   Check passed"
echo "  5. Configure trigger:"
echo "       Condition type: Metric threshold"
echo "       Alert when:     Any time series violates"
echo "       Threshold:      is below 1 for 5 minutes"
echo "  6. Click 'Done'"
echo "  7. Add notification channel: select '$EMAIL' channel created in Step 2"
echo "  8. Policy name: pyserver-down-alert"
echo "  9. Click 'Create Policy'"
echo ""
echo "============================================="
echo "[Step 5] Test end-to-end:"
echo "============================================="
echo ""
echo "  # Take the server down:"
echo "  gcloud compute ssh pyserver-vm --zone=us-central1-a -- sudo systemctl stop pyserver"
echo ""
echo "  # Wait 3-5 minutes -> alert email arrives"
echo "  # Screenshot the email as proof"
echo ""
echo "  # Bring it back:"
echo "  gcloud compute ssh pyserver-vm --zone=us-central1-a -- sudo systemctl start pyserver"
echo ""
echo "  # Wait 2 minutes -> recovery notification arrives"
echo ""
echo "  # Verify server is back:"
echo "  curl http://$VM_IP:8080/health"
echo "============================================="
