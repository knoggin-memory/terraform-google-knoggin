# SPDX-License-Identifier: Apache-2.0
# The public edge: an address, a Google-managed certificate for the host name, and an
# SSL policy for the Gateway the chart's values describe.

resource "google_compute_global_address" "public" {
  project = var.project_id
  name    = "${var.name}-public"
  labels  = var.labels

  depends_on = [google_project_service.this]
}

resource "google_certificate_manager_dns_authorization" "this" {
  project = var.project_id
  name    = var.name
  domain  = var.hostname
  labels  = var.labels

  depends_on = [google_project_service.this]
}

resource "google_certificate_manager_certificate" "this" {
  project = var.project_id
  name    = var.name
  labels  = var.labels

  managed {
    domains            = [var.hostname]
    dns_authorizations = [google_certificate_manager_dns_authorization.this.id]
  }
}

resource "google_certificate_manager_certificate_map" "this" {
  project = var.project_id
  name    = var.name
  labels  = var.labels

  depends_on = [google_project_service.this]
}

resource "google_certificate_manager_certificate_map_entry" "this" {
  project      = var.project_id
  name         = var.name
  map          = google_certificate_manager_certificate_map.this.name
  hostname     = var.hostname
  certificates = [google_certificate_manager_certificate.this.id]
  labels       = var.labels
}

resource "google_compute_ssl_policy" "this" {
  project         = var.project_id
  name            = var.name
  profile         = "MODERN"
  min_tls_version = "TLS_1_2"

  depends_on = [google_project_service.this]
}

locals {
  dns_records = {
    address = {
      name    = "${var.hostname}."
      type    = "A"
      rrdatas = [google_compute_global_address.public.address]
    }
    certificate = {
      name    = google_certificate_manager_dns_authorization.this.dns_resource_record[0].name
      type    = google_certificate_manager_dns_authorization.this.dns_resource_record[0].type
      rrdatas = [google_certificate_manager_dns_authorization.this.dns_resource_record[0].data]
    }
  }
}

# Written only when a managed zone is named; otherwise the output dns_records lists them.
resource "google_dns_record_set" "this" {
  for_each     = var.dns_zone == null ? {} : local.dns_records
  project      = var.project_id
  managed_zone = var.dns_zone
  name         = each.value.name
  type         = each.value.type
  ttl          = 300
  rrdatas      = each.value.rrdatas

  depends_on = [google_project_service.this]
}
