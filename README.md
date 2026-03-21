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
- `socket_api_token` - Socket.dev API token (required, pass via `TF_VAR_socket_api_token`)
- `domain` - Hostname for path-based routing (required)
- `registries` - Map of registry name to upstream URL (default: npm only)
- `ssl_cert` / `ssl_key` - SSL certificate PEM content (required)
- `socket_fail_open` - Allow requests when Socket API is unreachable (default: true)
- `min_instances` / `max_instances` - Scaling bounds (default: 1 / 10)
- `cpu` / `memory` - Container resources (default: 1 / 512Mi)

## Registries

The `registries` variable controls path-based routing. Each entry creates a route at `/<name>` that proxies to the upstream URL.

```hcl
registries = {
  npm  = "https://registry.npmjs.org"
  pypi = "https://pypi.org"
}
```

Configure npm to use the firewall:

```bash
npm config set registry https://registry.company.com/npm
```

Configure pip:

```bash
pip install --index-url https://registry.company.com/pypi/simple/ <package>
```

The `domain` variable must match the hostname that clients send in the Host header. If you use a custom DNS name (e.g., `registry.company.com`), set `domain` to that. If you use the Cloud Run URL directly, set `domain` to the hostname portion of the URL from `terraform output service_url`.

## Outputs

- `service_url` - URL of the deployed Cloud Run service
- `service_name` - Name of the Cloud Run service
- `service_id` - Fully qualified resource ID

## Verify the deployment

The service uses internal-only ingress, so test from a VM in the VPC or use `gcloud run services proxy`.

```bash
# Proxy the service locally
gcloud run services proxy socket-registry-firewall --region us-central1

# Health check
curl -s http://localhost:8080/health

# Test npm package fetch
curl -s http://localhost:8080/npm/lodash | head -c 200

# Full npm test
npm config set registry http://localhost:8080/npm
npm install lodash
```

## Troubleshooting

**Container crashes on startup**
Check Cloud Run logs: `gcloud run services logs read socket-registry-firewall --region us-central1 --limit 50`. Common causes: missing or invalid SSL certificates, malformed socket.yml (check `terraform output` to verify secrets were created).

**404 errors on package requests**
The `domain` variable must match the Host header clients send. If using the Cloud Run URL, extract just the hostname (without `https://`). If using a custom domain, make sure DNS points to the Cloud Run service.

**Packages not being scanned**
Verify your API token has `packages` and `entitlements:list` scopes. Check the token at [socket.dev/dashboard/org/settings/api-tokens](https://socket.dev/dashboard/org/settings/api-tokens).

**Secret Manager version conflicts**
If you change secrets outside Terraform, the next `terraform apply` may show a diff. Run `terraform plan` first to review changes. To force a new secret version, taint the resource: `terraform taint google_secret_manager_secret_version.socket_yml`.

## Notes

Cloud Run mounts secret volumes as directories, not individual files. The template sets the `CONFIG_FILE` env var so the firewall reads `socket.yml` from the correct mounted path. SSL certificate paths in the generated socket.yml reference `/etc/nginx/ssl/cert/server-cert.pem` and `/etc/nginx/ssl/key/server-key.pem`.

## Other deployment options

- **Already on Kubernetes?** Use the [Helm chart](https://github.com/socketdev-demo/socket-firewall-helm)
- **On AWS?** See [socket-firewall-aws-ecs-fargate](https://github.com/socketdev-demo/socket-firewall-aws-ecs-fargate)
- **On Azure?** See [socket-firewall-azure-container-apps](https://github.com/socketdev-demo/socket-firewall-azure-container-apps)
