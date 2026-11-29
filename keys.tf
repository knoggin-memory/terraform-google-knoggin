# SPDX-License-Identifier: Apache-2.0
# Cloud KMS: the master key, and a key that encrypts Kubernetes Secrets in the cluster.
# Neither can be destroyed through Terraform: destroying a key version loses every
# snapshot it wrapped.

resource "google_kms_key_ring" "this" {
  project  = var.project_id
  name     = var.name
  location = var.region

  depends_on = [google_project_service.this]
}

resource "google_kms_crypto_key" "master" {
  name            = "${var.name}-master"
  key_ring        = google_kms_key_ring.this.id
  purpose         = "ENCRYPT_DECRYPT"
  rotation_period = "${var.master_key_rotation_days * 86400}s"
  deletion_policy = "PREVENT"
  labels          = var.labels

  version_template {
    algorithm        = "GOOGLE_SYMMETRIC_ENCRYPTION"
    protection_level = var.kms_protection_level
  }
}

resource "google_kms_crypto_key" "gke_secrets" {
  name            = "${var.name}-gke-secrets"
  key_ring        = google_kms_key_ring.this.id
  purpose         = "ENCRYPT_DECRYPT"
  rotation_period = "${365 * 86400}s"
  deletion_policy = "PREVENT"
  labels          = var.labels

  version_template {
    algorithm        = "GOOGLE_SYMMETRIC_ENCRYPTION"
    protection_level = var.kms_protection_level
  }
}

# Authoritative: the router is the only principal that may use the master key.
resource "google_kms_crypto_key_iam_policy" "master" {
  crypto_key_id = google_kms_crypto_key.master.id
  policy_data = jsonencode({
    bindings = [{
      role    = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
      members = ["serviceAccount:${google_service_account.router.email}"]
    }]
  })
}

# Authoritative: only the GKE service agent, which exists once the container API is on.
resource "google_kms_crypto_key_iam_policy" "gke_secrets" {
  crypto_key_id = google_kms_crypto_key.gke_secrets.id
  policy_data = jsonencode({
    bindings = [{
      role    = "roles/cloudkms.cryptoKeyEncrypterDecrypter"
      members = ["serviceAccount:service-${data.google_project.this.number}@container-engine-robot.iam.gserviceaccount.com"]
    }]
  })

  depends_on = [google_project_service.this]
}
