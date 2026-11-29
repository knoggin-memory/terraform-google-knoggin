# SPDX-License-Identifier: Apache-2.0
# The Google APIs the module uses. Nothing turns them off on destroy: other things in
# the project may use them.

locals {
  apis = concat(
    ["container", "sqladmin", "servicenetworking", "cloudkms", "storage", "certificatemanager", "compute"],
    var.dns_zone == null ? [] : ["dns"],
  )
}

resource "google_project_service" "this" {
  for_each           = var.enable_apis ? toset([for a in local.apis : "${a}.googleapis.com"]) : toset([])
  project            = var.project_id
  service            = each.key
  disable_on_destroy = false
}

data "google_project" "this" {
  project_id = var.project_id
}
