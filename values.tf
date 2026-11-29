# SPDX-License-Identifier: Apache-2.0
# The Knoggin chart's values for this deployment: the one place they are rendered. They
# hold no secret. The release submodule installs the chart with them;
# tests/golden/chart-values.json is what they render to in the module's tests, and
# scripts/check-render.sh renders the chart with that file.

locals {
  # The chart's base name for its objects: the release name when it holds "knoggin",
  # else <release>-knoggin, cut to 42 characters.
  fullname = trimsuffix(substr(strcontains(var.release_name, "knoggin") ? var.release_name : "${var.release_name}-knoggin", 0, 42), "-")

  # The Cloud SQL Auth Proxy, a native sidecar of the router and the lifecycle job. It
  # listens on 127.0.0.1:5432 and logs in to the database as the pod's service account.
  sql_proxy = {
    name  = "cloud-sql-proxy"
    image = var.sql_proxy_image
    args  = ["--private-ip", "--auto-iam-authn", "--structured-logs", "--port=5432", google_sql_database_instance.this.connection_name]
    securityContext = {
      runAsNonRoot             = true
      allowPrivilegeEscalation = false
      readOnlyRootFilesystem   = true
      capabilities             = { drop = ["ALL"] }
    }
    resources = {
      requests = { cpu = "50m", memory = "64Mi" }
      limits   = { memory = "128Mi" }
    }
  }

  router_service = "${local.fullname}-router"

  chart_values = {
    image = {
      repository = split("@", var.image)[0]
      digest     = split("@", var.image)[1]
    }
    server = {
      publicUrl = "https://${var.hostname}"
      # Google's load balancer front ends.
      trustedProxies = ["35.191.0.0/16", "130.211.0.0/22"]
    }
    auth = {
      issuer              = var.auth_issuer
      webClientId         = var.auth_web_client_id
      adminSubjects       = var.admin_subjects
      adminEmails         = var.admin_emails
      allowedEmails       = var.allowed_emails
      allowedEmailDomains = var.allowed_email_domains
    }
    state = {
      backend               = "postgres"
      postgresLifecycleRole = google_sql_user.lifecycle.name
    }
    keys = {
      provider    = "cloud_kms"
      cloudKmsKey = google_kms_crypto_key.master.id
    }
    storage = {
      provider = "gcs"
      bucket   = google_storage_bucket.snapshots.name
    }
    secrets = {
      existingSecret          = "knoggin-router"
      existingLifecycleSecret = "knoggin-lifecycle"
    }
    containers = {
      memoryMib  = var.container_memory_mib
      poolTarget = var.pool_target
      max        = var.max_containers
    }
    retention = { days = var.retention_days }
    limits = {
      storedBytesPerUser      = var.stored_bytes_per_user
      storedBytesPerSharedApp = var.stored_bytes_per_shared_app
    }
    users = merge(
      {
        namespace        = { create = true, name = var.users_namespace }
        runtimeClassName = "gvisor"
        cpu = {
          # The lowest request Autopilot does not raise: it keeps CPU to memory at 1:6.5
          # at most, and gives a pod with its own node selector half a CPU at least.
          requestMillis = max(var.user_node_separation ? 500 : 100, ceil(var.container_memory_mib * 1000 / (1024 * 6.5)))
          limitMillis   = 1000
        }
      },
      # With nodes of their own, Autopilot gives user pods nodes no router pod shares.
      {
        for k, v in {
          nodeSelector = { "knoggin.dev/pool" = "users" }
          tolerations  = [{ key = "knoggin.dev/pool", operator = "Equal", value = "users", effect = "NoSchedule" }]
        } : k => v if var.user_node_separation
      },
    )
    router = {
      serviceAccount = { annotations = { "iam.gke.io/gcp-service-account" = google_service_account.router.email } }
      sidecars       = [local.sql_proxy]
      # Settings the chart has no value for.
      extraEnv = [
        { name = "KNOGGIN_AUTH__OPEN_SIGN_UP", value = tostring(var.open_sign_up) },
        { name = "KNOGGIN_CONTAINERS__MAX_PER_USER", value = tostring(var.max_containers_per_user) },
        { name = "KNOGGIN_LIMITS__KEY_MAX_DAYS", value = tostring(var.key_max_days) },
      ]
    }
    lifecycle = {
      serviceAccount = { annotations = { "iam.gke.io/gcp-service-account" = google_service_account.lifecycle.email } }
      sidecars       = [local.sql_proxy]
    }
    httpRoute = {
      enabled    = true
      parentRefs = [{ name = var.release_name }]
      hostnames  = [var.hostname]
    }
    extraObjects = [
      {
        apiVersion = "gateway.networking.k8s.io/v1"
        kind       = "Gateway"
        metadata = {
          name        = var.release_name
          annotations = { "networking.gke.io/certmap" = google_certificate_manager_certificate_map.this.name }
        }
        spec = {
          gatewayClassName = "gke-l7-global-external-managed"
          listeners        = [{ name = "https", protocol = "HTTPS", port = 443 }]
          addresses        = [{ type = "NamedAddress", value = google_compute_global_address.public.name }]
        }
      },
      {
        apiVersion = "networking.gke.io/v1"
        kind       = "GCPBackendPolicy"
        metadata   = { name = local.router_service }
        spec = {
          targetRef = { group = "", kind = "Service", name = local.router_service }
          # Request lines can carry search text, so the load balancer logs nothing.
          default = { timeoutSec = 300, logging = { enabled = false } }
        }
      },
      {
        apiVersion = "networking.gke.io/v1"
        kind       = "HealthCheckPolicy"
        metadata   = { name = local.router_service }
        spec = {
          targetRef = { group = "", kind = "Service", name = local.router_service }
          default   = { config = { type = "HTTP", httpHealthCheck = { port = 8080, requestPath = "/readyz" } } }
        }
      },
      {
        apiVersion = "networking.gke.io/v1"
        kind       = "GCPGatewayPolicy"
        metadata   = { name = var.release_name }
        spec = {
          targetRef = { group = "gateway.networking.k8s.io", kind = "Gateway", name = var.release_name }
          default   = { sslPolicy = google_compute_ssl_policy.this.name }
        }
      },
    ]
  }
}
