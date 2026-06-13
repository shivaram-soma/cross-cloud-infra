#!/bin/bash
# GCP VM startup script — runs automatically on first boot when attached to the instance.
# Downloads the server and runs it as a systemd service so it survives reboots.

set -e

apt-get update
apt-get install -y python3 curl

# Fetch the server code from your GitHub repo (update the URL to your repo)
curl -fsSL https://raw.githubusercontent.com/shivaram-soma/cross-cloud-aws-gcp/main/gcp/server.py \
  -o /opt/server.py

cat > /etc/systemd/system/pyserver.service << 'UNIT'
[Unit]
Description=Simple Python HTTP server
After=network.target

[Service]
ExecStart=/usr/bin/python3 /opt/server.py
Restart=always
User=www-data

[Install]
WantedBy=multi-user.target
UNIT

systemctl daemon-reload
systemctl enable --now pyserver
