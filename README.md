# Socket Firewall - GCP Cloud Run (Terraform)

Terraform template for deploying the [Socket Registry Firewall](https://github.com/SocketDev/socket-nginx-firewall) on GCP Cloud Run.

## What it provisions

- Cloud Run v2 service (internal-only ingress)
- Secret Manager secrets for API token, socket.yml, and SSL certificates
- IAM bindings for Cloud Run to access secrets
- VPC networking (connector or Direct VPC egress)
- Instance auto-scaling

## Prerequisites

- Terraform >= 1.5
- `gcloud` CLI configured with appropriate permissions
- A GCP project with Cloud Run and Secret Manager APIs enabled
- A VPC network (for internal-only access)
- A Socket.dev API token ([create one here](https://socket.dev/dashboard/org/settings/api-tokens)) with `packages` and `entitlements:list` scopes
- SSL certificate and private key files

## Usage

```bash
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values

terraform init
terraform plan
terraform apply
```

## Inputs

See `variables.tf` for all configurable inputs with descriptions and defaults.

Key variables:
- `project_id` - GCP project ID (required)
- `socket_api_token` - Socket.dev API token (required)
- `socket_yml_content` - Contents of your socket.yml config (required)
- `ssl_cert` / `ssl_key` - SSL certificate PEM content (required)
- `min_instances` / `max_instances` - Scaling bounds (default: 1 / 4)
- `cpu` / `memory` - Container resources (default: 2 / 4Gi)

## Notes

Cloud Run mounts secret volumes as directories, not individual files. The template sets the `CONFIG_FILE` env var so the firewall reads `socket.yml` from the correct mounted path. SSL certificate paths in your `socket.yml` should reference `/etc/nginx/ssl/cert/server-cert.pem` and `/etc/nginx/ssl/key/server-key.pem`.

## Other deployment options

- **Already on Kubernetes?** Use the [Helm chart](https://github.com/socketdev-demo/socket-firewall-helm)
- **On AWS?** See [socket-firewall-aws-ecs-fargate](https://github.com/socketdev-demo/socket-firewall-aws-ecs-fargate)
- **On Azure?** See [socket-firewall-azure-container-apps](https://github.com/socketdev-demo/socket-firewall-azure-container-apps)
