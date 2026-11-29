# SPDX-License-Identifier: Apache-2.0
# The GKE Autopilot cluster. Network policy enforcement and Workload Identity are always
# on in Autopilot.

resource "google_service_account" "nodes" {
  project      = var.project_id
  account_id   = "${var.name}-nodes"
  display_name = "Knoggin cluster nodes"

  depends_on = [google_project_service.this]
}

resource "google_project_iam_member" "nodes" {
  project = var.project_id
  role    = "roles/container.defaultNodeServiceAccount"
  member  = "serviceAccount:${google_service_account.nodes.email}"
}

resource "google_container_cluster" "this" {
  project          = var.project_id
  name             = var.name
  location         = var.region
  enable_autopilot = true
  network          = google_compute_network.this.id
  subnetwork       = google_compute_subnetwork.nodes.id
  resource_labels  = var.labels

  ip_allocation_policy {
    cluster_secondary_range_name  = "pods"
    services_secondary_range_name = "services"
  }

  private_cluster_config {
    enable_private_nodes = true
  }

  # The DNS endpoint is authorized by IAM, so kubectl and the Helm provider reach the
  # control plane with no bastion and no address allow list. No IP endpoint.
  control_plane_endpoints_config {
    dns_endpoint_config {
      allow_external_traffic = true
    }
    ip_endpoints_config {
      enabled = false
    }
  }

  release_channel {
    channel = var.release_channel
  }

  # Kubernetes Secrets, which hold Knoggin's keys, are encrypted with a key of this
  # deployment.
  database_encryption {
    state    = "ENCRYPTED"
    key_name = google_kms_crypto_key.gke_secrets.id
  }

  gateway_api_config {
    channel = "CHANNEL_STANDARD"
  }

  cluster_autoscaling {
    auto_provisioning_defaults {
      service_account = google_service_account.nodes.email
    }
  }

  deletion_protection = var.deletion_protection

  lifecycle {
    precondition {
      condition     = length(var.admin_subjects) + length(var.admin_emails) > 0
      error_message = "Name at least one admin in admin_subjects (recommended) or admin_emails."
    }
    # The router's own rule, checked before anything is built.
    precondition {
      condition     = var.open_sign_up != (length(var.allowed_emails) + length(var.allowed_email_domains) > 0)
      error_message = "Name who may use Knoggin in allowed_emails or allowed_email_domains, or set open_sign_up = true to give everyone the sign-in provider admits an account; not both."
    }
  }

  depends_on = [google_kms_crypto_key_iam_policy.gke_secrets, google_project_iam_member.nodes]
}
