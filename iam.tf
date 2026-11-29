# SPDX-License-Identifier: Apache-2.0
# The router's and the lifecycle job's Google identities, and the Kubernetes service
# accounts Workload Identity lets act as them. User pods get no Google identity. The
# module makes no key or token for any account.

resource "google_service_account" "router" {
  project      = var.project_id
  account_id   = "${var.name}-router"
  display_name = "Knoggin router"

  depends_on = [google_project_service.this]
}

resource "google_service_account" "lifecycle" {
  project      = var.project_id
  account_id   = "${var.name}-lifecycle"
  display_name = "Knoggin lifecycle job"

  depends_on = [google_project_service.this]
}

# Both log in to the database through the proxy. No condition: the project is
# dedicated and holds one instance.
resource "google_project_iam_member" "database" {
  for_each = {
    for p in setproduct(["router", "lifecycle"], ["roles/cloudsql.client", "roles/cloudsql.instanceUser"]) :
    "${p[0]} ${p[1]}" => { account = p[0], role = p[1] }
  }
  project = var.project_id
  role    = each.value.role
  member  = "serviceAccount:${each.value.account == "router" ? google_service_account.router.email : google_service_account.lifecycle.email}"
}

# The chart's service accounts, named after its base name (values.tf).
resource "google_service_account_iam_member" "router_workload" {
  service_account_id = google_service_account.router.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${var.namespace}/${local.fullname}-router]"
}

resource "google_service_account_iam_member" "lifecycle_workload" {
  service_account_id = google_service_account.lifecycle.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "serviceAccount:${var.project_id}.svc.id.goog[${var.namespace}/${local.fullname}-lifecycle]"
}
