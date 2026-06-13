# AWS vs GCP — Side-by-Side Comparison

Built from hands-on experience running both halves of this project.

## Identity & Access Management

| Aspect | AWS | GCP |
|--------|-----|-----|
| Model | JSON policy documents attached to principals or resources | IAM roles bound to members (users/service accounts) on resources |
| Least privilege unit | Individual API action (e.g., `s3:GetObject`) | Role (e.g., `roles/storage.objectViewer`) |
| This project | Bucket policy: `s3:GetObject` on `/*` only | Firewall rule scoped by network tag; server runs as `www-data` |

**Key insight**: AWS IAM is action-level; GCP IAM is role-level. AWS gives finer-grained control but requires more verbose policy documents.

## Networking

| Aspect | AWS | GCP |
|--------|-----|-----|
| Firewall model | Security Groups (stateful, attached to instances) | VPC Firewall Rules (network-level, tag-targeted) |
| Default behavior | All inbound blocked by default | All inbound blocked by default |
| This project | S3 website endpoint — no security group needed | `allow-pyserver` rule opens TCP:8080 for `--target-tags=pyserver` |

**Key insight**: GCP firewall rules apply to all VMs with a matching tag — easier to manage at scale. AWS Security Groups are instance-specific — more isolation but more management overhead.

## Monitoring & Observability

| Aspect | AWS | GCP |
|--------|-----|-----|
| Service name | CloudWatch | Cloud Monitoring |
| Uptime checks | CloudWatch Synthetics (paid) | Built-in uptime checks (free) |
| Metrics region quirk | Billing metrics only in `us-east-1` | Global |
| Alerting | SNS → email/Lambda/SQS | Alerting policy → notification channel |
| This project | CloudWatch billing alarm at $1 threshold | Uptime check on `/health` every 1 min → email alert |

**Key insight**: GCP's uptime checks are simpler to set up and free. AWS CloudWatch Synthetics (canaries) are more powerful but paid.

## Static Site Hosting

| Aspect | AWS | GCP |
|--------|-----|-----|
| Service | S3 Static Website Hosting | Cloud Storage + Load Balancer (or Firebase Hosting) |
| HTTPS | Requires CloudFront | Requires Load Balancer or Firebase |
| Cost | ~$0.023/GB storage + request charges | Similar |
| Custom domain | Via Route 53 or external DNS | Via Cloud DNS or external |

**Key insight**: AWS S3 static hosting is simpler to set up for pure HTTP. For HTTPS, both clouds require an additional layer (CloudFront on AWS, Load Balancer on GCP).

## VM Management

| Aspect | AWS | GCP |
|--------|-----|-----|
| Free tier VM | EC2 `t2.micro` / `t3.micro` | Compute Engine `e2-micro` |
| Bootstrap | User data (cloud-init) | Startup script (Metadata server) |
| Service management | systemd (same on both) | systemd (same on both) |
| SSH | EC2 key pair | OS Login or project SSH keys |

## Cost Awareness

- Both clouds: **always set a billing alarm** before creating resources
- AWS billing alarms must be created in `us-east-1` regardless of where your resources run
- GCP: Budget alerts are under Billing → Budgets & alerts
- Free tier VMs (`e2-micro` on GCP, `t2.micro` on AWS) are sufficient for learning projects
