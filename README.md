# Cross-Cloud Infrastructure — AWS + GCP

![AWS S3](https://img.shields.io/badge/AWS-S3%20Static%20Site-orange?logo=amazonaws)
![GCP](https://img.shields.io/badge/GCP-Compute%20Engine-blue?logo=googlecloud)
![CI](https://github.com/shivaram-soma/cross-cloud-aws-gcp/actions/workflows/deploy.yml/badge.svg)

Hands-on multi-cloud infrastructure project demonstrating AWS and GCP side-by-side: a static website on S3 with CloudWatch monitoring, and a Python HTTP server on a GCP Compute Engine VM with Cloud Monitoring uptime checks and systemd service management.

## Architecture

```
┌─────────────────────────────────────┐   ┌─────────────────────────────────────┐
│              AWS                    │   │              GCP                    │
│                                     │   │                                     │
│  S3 Bucket (static website hosting) │   │  Compute Engine VM (e2-micro)       │
│  ├─ index.html                      │   │  ├─ Python HTTP server (port 8080)  │
│  ├─ error.html                      │   │  ├─ systemd service (auto-restart)  │
│  ├─ IAM bucket policy (GetObject)   │   │  ├─ Firewall rule (tcp:8080)        │
│  └─ CloudWatch request metrics      │   │  └─ Cloud Monitoring uptime check   │
│     └─ Billing alarm ($1 threshold) │   │     └─ Email alerting policy        │
└─────────────────────────────────────┘   └─────────────────────────────────────┘
```

## Key Concepts Demonstrated

### IAM & Access Control
- **AWS**: Bucket policy with least-privilege `s3:GetObject` on `/*` only (no ListBucket, no writes)
- **GCP**: firewall rule scoped by target tag; systemd runs server as `www-data` (not root)

### Networking
- **AWS**: S3 website endpoint is public HTTP; CloudFront optional for HTTPS
- **GCP**: VPC firewall rule `allow-pyserver` opens TCP 8080 to all (`0.0.0.0/0`)

### Monitoring & Alerting
- **AWS**: CloudWatch `EstimatedCharges` alarm → SNS → email (in `us-east-1`)
- **GCP**: Cloud Monitoring uptime check on `/health` every 1 min → alerting policy → email

## Repository Structure

```
cross-cloud-aws-gcp/
├── aws/
│   ├── index.html              # S3 static site — main page
│   ├── error.html              # S3 static site — 404/error page
│   └── s3-bucket-policy.json   # IAM bucket policy (public read)
├── gcp/
│   ├── server.py               # Dependency-free Python HTTP server
│   └── startup-script.sh       # VM bootstrap: installs and starts systemd service
├── terraform/
│   ├── aws/main.tf             # S3 bucket + policy as code
│   └── gcp/main.tf             # VM + firewall rule as code
├── .github/workflows/
│   └── deploy.yml              # S3 sync on push to main
├── COMPARISON.md               # AWS vs GCP side-by-side analysis
├── DEPLOYMENT.md               # Step-by-step setup guide
└── README.md
```

## Quick Start

### AWS — S3 Static Site

```bash
# Create bucket (replace with a globally unique name)
aws s3 mb s3://shivaram-static-site --region ap-south-1

# Enable static website hosting
aws s3 website s3://shivaram-static-site \
  --index-document index.html \
  --error-document error.html

# Apply bucket policy
aws s3api put-bucket-policy \
  --bucket shivaram-static-site \
  --policy file://aws/s3-bucket-policy.json

# Sync files
aws s3 sync aws/ s3://shivaram-static-site --exclude "*.json"
```

### GCP — Compute Engine VM

```bash
# Create VM with startup script
gcloud compute instances create pyserver-vm \
  --zone=us-central1-a \
  --machine-type=e2-micro \
  --image-family=ubuntu-2204-lts \
  --image-project=ubuntu-os-cloud \
  --metadata-from-file startup-script=gcp/startup-script.sh \
  --tags=pyserver

# Allow traffic on port 8080
gcloud compute firewall-rules create allow-pyserver \
  --allow=tcp:8080 \
  --target-tags=pyserver \
  --description="Python HTTP server"

# Get external IP and verify
EXTERNAL_IP=$(gcloud compute instances describe pyserver-vm \
  --zone=us-central1-a --format="get(networkInterfaces[0].accessConfigs[0].natIP)")
curl http://$EXTERNAL_IP:8080/health
```

## Live Endpoints (after deployment)

- **AWS S3 site**: `http://shivaram-static-site.s3-website.ap-south-1.amazonaws.com`
- **GCP server**: `http://<VM_EXTERNAL_IP>:8080`
- **GCP health**: `http://<VM_EXTERNAL_IP>:8080/health`

## Cleanup

```bash
# GCP — delete VM (stops billing)
gcloud compute instances delete pyserver-vm --zone=us-central1-a

# AWS — S3 two tiny files is ~$0/month; keep the site as a live demo
# Keep the billing alarm active always
```
