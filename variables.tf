variable "project_id" {
  description = "GCP project ID"
  type        = string
}

variable "region" {
  description = "GCP region for Cloud Run deployment"
  type        = string
  default     = "us-central1"
}

variable "service_name" {
  description = "Name of the Cloud Run service"
  type        = string
  default     = "socket-registry-firewall"
}

variable "firewall_image" {
  description = "Docker image for the Socket Registry Firewall"
  type        = string
  default     = "socketdev/socket-registry-firewall:latest"
}

# ── Secrets ──────────────────────────────────────────────────────────

variable "socket_api_token" {
  description = "Socket Security API token"
  type        = string
  sensitive   = true
}

variable "ssl_cert" {
  description = "PEM-encoded SSL certificate"
  type        = string
  sensitive   = true
}

variable "ssl_key" {
  description = "PEM-encoded SSL private key"
  type        = string
  sensitive   = true
}

# ── Firewall config ─────────────────────────────────────────────────

variable "registries" {
  description = "Map of registry name to upstream URL. Each entry creates a path-based route (e.g., npm = https://registry.npmjs.org creates /npm)."
  type        = map(string)
  default = {
    npm = "https://registry.npmjs.org"
  }
}

variable "domain" {
  description = "Hostname for path-based routing (e.g., registry.company.com). Use the URL from the first deploy or your custom DNS name."
  type        = string
}

variable "socket_fail_open" {
  description = "If true, allow requests when Socket API is unreachable"
  type        = bool
  default     = true
}

# ── Redis ────────────────────────────────────────────────────────────

variable "redis_enabled" {
  description = "Enable Redis caching"
  type        = bool
  default     = false
}

variable "redis_host" {
  description = "Redis host address"
  type        = string
  default     = ""
}

variable "redis_port" {
  description = "Redis port"
  type        = number
  default     = 6379
}

# ── Scaling & resources ─────────────────────────────────────────────

variable "min_instances" {
  description = "Minimum number of Cloud Run instances"
  type        = number
  default     = 1
}

variable "max_instances" {
  description = "Maximum number of Cloud Run instances"
  type        = number
  default     = 10
}

variable "cpu" {
  description = "CPU allocation per instance (e.g. '1', '2')"
  type        = string
  default     = "1"
}

variable "memory" {
  description = "Memory allocation per instance (e.g. '512Mi', '1Gi')"
  type        = string
  default     = "512Mi"
}

# ── Networking ───────────────────────────────────────────────────────

variable "vpc_network" {
  description = "VPC network name or self_link for Direct VPC egress"
  type        = string
  default     = ""
}

variable "vpc_subnet" {
  description = "Subnet name or self_link for Direct VPC egress"
  type        = string
  default     = ""
}

variable "vpc_connector_name" {
  description = "Serverless VPC Access connector name (full resource path). If set, used instead of Direct VPC egress."
  type        = string
  default     = ""
}

# ── Access ───────────────────────────────────────────────────────────

variable "invoker_members" {
  description = "IAM members allowed to invoke the service (e.g. ['serviceAccount:sa@project.iam.gserviceaccount.com'])"
  type        = list(string)
  default     = []
}

# ── Labels ───────────────────────────────────────────────────────────

variable "labels" {
  description = "Labels to apply to all resources"
  type        = map(string)
  default     = {}
}
