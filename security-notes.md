# Security and IAM Notes

## AWS Security

### IAM

Principle of Least Privilege followed.

Permissions granted only for:

- S3 Bucket Access
- CloudWatch Monitoring
- Billing Alerts

### S3 Security

Bucket configured with:

- Public access blocked
- IAM controlled access
- Versioning enabled (if configured)

---

## GCP Security

### Compute Engine

Firewall Rules:

- HTTP (80)
- HTTPS (443)
- SSH (22)

Only required ports exposed.

### Monitoring

- Uptime Monitoring enabled
- VM health checks configured

---

## Security Decisions

1. Least Privilege IAM Roles
2. Restricted Firewall Access
3. Monitoring and Alerting Enabled
4. No Hardcoded Secrets
5. Cloud-native Security Controls Used
