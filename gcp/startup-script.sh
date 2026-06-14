#!/bin/bash
# =============================================================================
# GCP Compute Engine VM Bootstrap Script
# =============================================================================
# This script runs ONCE automatically on first boot via GCP instance metadata.
# It installs everything the Python server needs and registers it as a
# systemd service so it auto-starts on every reboot and auto-restarts on crash.
#
# How to attach this to a VM:
#   gcloud compute instances create pyserver-vm \
#     --zone=us-central1-a \
#     --machine-type=e2-micro \
#     --image-family=ubuntu-2204-lts \
#     --image-project=ubuntu-os-cloud \
#     --metadata-from-file startup-script=gcp/startup-script.sh \
#     --tags=pyserver
#
# After boot, check progress:
#   gcloud compute ssh pyserver-vm --zone=us-central1-a -- sudo journalctl -u pyserver -f
# =============================================================================

set -euo pipefail

# ── Logging helpers ───────────────────────────────────────────────────────────
LOG_FILE="/var/log/startup-script.log"
exec > >(tee -a "$LOG_FILE") 2>&1   # all output goes to console AND the log file

ts()  { date "+%Y-%m-%d %H:%M:%S"; }
info(){ echo "$(ts)  [INFO]  $*"; }
err() { echo "$(ts)  [ERROR] $*" >&2; }

info "========================================="
info "Starting GCP VM bootstrap"
info "========================================="

# ── 1. System update & install deps ──────────────────────────────────────────
info "Updating package lists..."
apt-get update -qq

info "Installing Python3, curl, logrotate..."
apt-get install -y --no-install-recommends \
    python3 \
    python3-pip \
    curl \
    logrotate

info "System packages installed."

# ── 2. Create application directory with correct ownership ───────────────────
APP_DIR="/opt/pyserver"
info "Creating app directory: $APP_DIR"
mkdir -p "$APP_DIR"
chown www-data:www-data "$APP_DIR"

# ── 3. Fetch server code from GitHub ─────────────────────────────────────────
# IMPORTANT: Update YOUR_GITHUB_USERNAME before deploying
GITHUB_RAW="https://raw.githubusercontent.com/shivaram-soma/cross-cloud-infra/main/gcp/server.py"

info "Downloading server.py from: $GITHUB_RAW"
curl -fsSL "$GITHUB_RAW" -o "$APP_DIR/server.py"
chown www-data:www-data "$APP_DIR/server.py"
chmod 644 "$APP_DIR/server.py"

info "server.py downloaded successfully ($(wc -c < "$APP_DIR/server.py") bytes)"

# ── 4. Create dedicated log directory for the service ────────────────────────
LOG_DIR="/var/log/pyserver"
mkdir -p "$LOG_DIR"
chown www-data:www-data "$LOG_DIR"

# ── 5. Write the systemd service unit file ───────────────────────────────────
info "Writing systemd unit file..."

cat > /etc/systemd/system/pyserver.service << 'UNIT'
[Unit]
Description=GCP Python HTTP Server — cross-cloud demo
Documentation=https://github.com/shivaram-soma/cross-cloud-infra
After=network-online.target
Wants=network-online.target

[Service]
# Run as unprivileged user — principle of least privilege
User=www-data
Group=www-data
WorkingDirectory=/opt/pyserver

# The Python server process
ExecStart=/usr/bin/python3 /opt/pyserver/server.py
ExecReload=/bin/kill -HUP $MAINPID

# Restart policy: always restart on crash, wait 10s between attempts
Restart=always
RestartSec=10

# Timeouts
TimeoutStartSec=30
TimeoutStopSec=10

# Send stdout/stderr to systemd journal (view with: journalctl -u pyserver)
StandardOutput=journal
StandardError=journal
SyslogIdentifier=pyserver

# Environment
Environment=PORT=8080

# Security hardening
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/var/log/pyserver
PrivateTmp=yes

[Install]
WantedBy=multi-user.target
UNIT

info "systemd unit file written."

# ── 6. Set up logrotate for the pyserver journal logs ────────────────────────
info "Configuring logrotate..."
cat > /etc/logrotate.d/pyserver << 'ROTATE'
/var/log/pyserver/*.log {
    daily
    rotate 7
    compress
    delaycompress
    missingok
    notifempty
    create 640 www-data adm
    postrotate
        systemctl kill -s HUP pyserver || true
    endscript
}
ROTATE

# ── 7. Enable and start the service ──────────────────────────────────────────
info "Reloading systemd and enabling pyserver..."
systemctl daemon-reload
systemctl enable pyserver
systemctl start pyserver

info "Service started. Waiting 5 seconds for it to come up..."
sleep 5

# ── 8. Health check — verify the server is actually responding ───────────────
info "Running health check on localhost:8080/health ..."
MAX_ATTEMPTS=6
ATTEMPT=1

while [ "$ATTEMPT" -le "$MAX_ATTEMPTS" ]; do
    if curl -sf http://localhost:8080/health > /dev/null 2>&1; then
        info "Health check PASSED on attempt $ATTEMPT"
        break
    fi
    info "Health check attempt $ATTEMPT/$MAX_ATTEMPTS failed, retrying in 5s..."
    sleep 5
    ATTEMPT=$((ATTEMPT + 1))
done

if [ "$ATTEMPT" -gt "$MAX_ATTEMPTS" ]; then
    err "Health check FAILED after $MAX_ATTEMPTS attempts."
    err "Dumping service logs for debugging:"
    journalctl -u pyserver --no-pager -n 30 || true
    # Do not exit 1 — the service may still be starting; let systemd handle it
fi

# ── 9. Print final status ─────────────────────────────────────────────────────
info "========================================="
info "Bootstrap complete."
info "Service status:"
systemctl is-active pyserver && info "pyserver is ACTIVE" || err "pyserver is NOT active"
info ""
info "Useful commands once logged in:"
info "  sudo systemctl status pyserver"
info "  sudo journalctl -u pyserver -f"
info "  curl http://localhost:8080/"
info "  curl http://localhost:8080/health"
info "  curl http://localhost:8080/metrics"
info "Bootstrap log is at: $LOG_FILE"
info "========================================="
