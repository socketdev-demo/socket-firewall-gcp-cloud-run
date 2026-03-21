terraform {
  required_version = ">= 1.5"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 5.0"
    }
  }
}

provider "google" {
  project = var.project_id
  region  = var.region
}

locals {
  labels = merge(
    {
      managed-by = "terraform"
      app        = "socket-registry-firewall"
    },
    var.labels,
  )

  use_vpc_connector = var.vpc_connector_name != ""
  use_direct_vpc    = !local.use_vpc_connector && var.vpc_network != ""

  routes = [for name, upstream in var.registries : {
    path     = "/${name}"
    upstream = upstream
    registry = name
  }]

  socket_yml = yamlencode({
    ports = {
      http  = 8080
      https = 8443
    }
    socket = {
      api_url   = "https://api.socket.dev"
      fail_open = var.socket_fail_open
    }
    cache = {
      ttl = 600
    }
    ssl = {
      cert = "/etc/nginx/ssl/cert/server-cert.pem"
      key  = "/etc/nginx/ssl/key/server-key.pem"
    }
    path_routing = {
      enabled = true
      domain  = "${var.domain} localhost"
      routes  = local.routes
    }
  })
}

# ── Secret Manager secrets ───────────────────────────────────────────

resource "google_secret_manager_secret" "api_token" {
  secret_id = "${var.service_name}-api-token"
  labels    = local.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "api_token" {
  secret      = google_secret_manager_secret.api_token.id
  secret_data = var.socket_api_token
}

resource "google_secret_manager_secret" "socket_yml" {
  secret_id = "${var.service_name}-socket-yml"
  labels    = local.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "socket_yml" {
  secret      = google_secret_manager_secret.socket_yml.id
  secret_data = local.socket_yml
}

resource "google_secret_manager_secret" "ssl_cert" {
  secret_id = "${var.service_name}-ssl-cert"
  labels    = local.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "ssl_cert" {
  secret      = google_secret_manager_secret.ssl_cert.id
  secret_data = var.ssl_cert
}

resource "google_secret_manager_secret" "ssl_key" {
  secret_id = "${var.service_name}-ssl-key"
  labels    = local.labels

  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "ssl_key" {
  secret      = google_secret_manager_secret.ssl_key.id
  secret_data = var.ssl_key
}

# ── IAM: Grant Cloud Run service account access to secrets ───────────

resource "google_project_service_identity" "cloud_run" {
  provider = google
  project  = var.project_id
  service  = "run.googleapis.com"
}

locals {
  secret_ids = [
    google_secret_manager_secret.api_token.secret_id,
    google_secret_manager_secret.socket_yml.secret_id,
    google_secret_manager_secret.ssl_cert.secret_id,
    google_secret_manager_secret.ssl_key.secret_id,
  ]
}

resource "google_secret_manager_secret_iam_member" "cloud_run_access" {
  for_each  = toset(local.secret_ids)
  secret_id = each.value
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${google_project_service_identity.cloud_run.email}"
}

# ── Cloud Run v2 service ─────────────────────────────────────────────

resource "google_cloud_run_v2_service" "firewall" {
  name     = var.service_name
  location = var.region
  labels   = local.labels
  ingress  = "INGRESS_TRAFFIC_INTERNAL_ONLY"

  template {
    labels = local.labels

    scaling {
      min_instance_count = var.min_instances
      max_instance_count = var.max_instances
    }

    # VPC access: connector or direct
    dynamic "vpc_access" {
      for_each = local.use_vpc_connector || local.use_direct_vpc ? [1] : []
      content {
        dynamic "network_interfaces" {
          for_each = local.use_direct_vpc ? [1] : []
          content {
            network    = var.vpc_network
            subnetwork = var.vpc_subnet
          }
        }
        connector = local.use_vpc_connector ? var.vpc_connector_name : null
        egress    = "ALL_TRAFFIC"
      }
    }

    volumes {
      name = "socket-yml"
      secret {
        secret       = google_secret_manager_secret.socket_yml.secret_id
        default_mode = 292 # 0444
        items {
          version = "latest"
          path    = "socket.yml"
        }
      }
    }

    volumes {
      name = "ssl-cert"
      secret {
        secret       = google_secret_manager_secret.ssl_cert.secret_id
        default_mode = 292
        items {
          version = "latest"
          path    = "server-cert.pem"
        }
      }
    }

    volumes {
      name = "ssl-key"
      secret {
        secret       = google_secret_manager_secret.ssl_key.secret_id
        default_mode = 256 # 0400
        items {
          version = "latest"
          path    = "server-key.pem"
        }
      }
    }

    containers {
      image = var.firewall_image

      ports {
        container_port = 8080
        name           = "http1"
      }

      resources {
        limits = {
          cpu    = var.cpu
          memory = var.memory
        }
      }

      # ── Environment variables ──────────────────────────────────────

      env {
        name = "SOCKET_SECURITY_API_TOKEN"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.api_token.secret_id
            version = "latest"
          }
        }
      }

      env {
        name  = "CONFIG_FILE"
        value = "/app/socket-yml/socket.yml"
      }

      env {
        name  = "REDIS_ENABLED"
        value = tostring(var.redis_enabled)
      }

      dynamic "env" {
        for_each = var.redis_enabled ? [1] : []
        content {
          name  = "REDIS_HOST"
          value = var.redis_host
        }
      }

      dynamic "env" {
        for_each = var.redis_enabled ? [1] : []
        content {
          name  = "REDIS_PORT"
          value = tostring(var.redis_port)
        }
      }

      # ── Volume mounts ──────────────────────────────────────────────

      volume_mounts {
        name       = "socket-yml"
        mount_path = "/app/socket-yml"
      }

      volume_mounts {
        name       = "ssl-cert"
        mount_path = "/etc/nginx/ssl/cert"
      }

      volume_mounts {
        name       = "ssl-key"
        mount_path = "/etc/nginx/ssl/key"
      }

      # ── Health checks ──────────────────────────────────────────────
      # Cloud Run v2 probes. The firewall health check is on port 8443
      # over HTTPS, but Cloud Run probes only support HTTP and TCP.
      # Use TCP liveness on the serving port, and an HTTP startup probe
      # on port 8080 if available, or TCP on 8443.

      startup_probe {
        tcp_socket {
          port = 8443
        }
        initial_delay_seconds = 5
        period_seconds        = 5
        failure_threshold     = 10
        timeout_seconds       = 3
      }

      liveness_probe {
        http_get {
          path = "/health"
          port = 8080
        }
        initial_delay_seconds = 10
        period_seconds        = 15
        failure_threshold     = 3
        timeout_seconds       = 5
      }
    }
  }

  depends_on = [
    google_secret_manager_secret_iam_member.cloud_run_access,
  ]
}

# ── IAM: restrict invocation to specified members ────────────────────

resource "google_cloud_run_v2_service_iam_member" "invokers" {
  for_each = toset(var.invoker_members)

  project  = var.project_id
  location = var.region
  name     = google_cloud_run_v2_service.firewall.name
  role     = "roles/run.invoker"
  member   = each.value
}
