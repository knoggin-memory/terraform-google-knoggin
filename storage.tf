# SPDX-License-Identifier: Apache-2.0
# The snapshot bucket. Only the lifecycle job deletes; the router writes create-only.

resource "google_storage_bucket" "snapshots" {
  project                     = var.project_id
  name                        = "${var.project_id}-${var.name}-snapshots"
  location                    = upper(var.region)
  storage_class               = "STANDARD"
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  force_destroy               = false
  labels                      = var.labels

  # Off: Knoggin's own 24-hour window is the undo.
  versioning {
    enabled = false
  }

  # Always written: a bucket made without it keeps deleted objects for 7 days.
  soft_delete_policy {
    retention_duration_seconds = var.undelete_days * 86400
  }

  # The one rule. No rule deletes a snapshot by age.
  lifecycle_rule {
    condition {
      age = 1
    }
    action {
      type = "AbortIncompleteMultipartUpload"
    }
  }

  depends_on = [google_project_service.this]
}

# What the lifecycle job may do in the bucket: list and delete, nothing more.
resource "google_project_iam_custom_role" "lifecycle_objects" {
  project     = var.project_id
  role_id     = "${replace(var.name, "-", "_")}LifecycleObjects"
  title       = "Knoggin lifecycle objects"
  permissions = ["storage.objects.list", "storage.objects.delete"]
}

resource "google_storage_bucket_iam_member" "router_create" {
  bucket = google_storage_bucket.snapshots.name
  role   = "roles/storage.objectCreator"
  member = "serviceAccount:${google_service_account.router.email}"
}

resource "google_storage_bucket_iam_member" "router_read" {
  bucket = google_storage_bucket.snapshots.name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:${google_service_account.router.email}"
}

resource "google_storage_bucket_iam_member" "lifecycle" {
  bucket = google_storage_bucket.snapshots.name
  role   = google_project_iam_custom_role.lifecycle_objects.id
  member = "serviceAccount:${google_service_account.lifecycle.email}"
}
