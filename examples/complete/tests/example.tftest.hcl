# SPDX-License-Identifier: Apache-2.0
# The example, applied against mock providers: nothing reaches Google Cloud or a
# cluster, and no credential is needed. Applied rather than planned, so the values the
# mocks make are known when they are compared.

# The provider checks the shape of these IDs on apply, so the mock gives realistic ones.
mock_provider "google" {
  mock_resource "google_compute_network" {
    defaults = { id = "projects/proj-test/global/networks/knoggin" }
  }
  mock_resource "google_compute_subnetwork" {
    defaults = { id = "projects/proj-test/regions/europe-west1/subnetworks/knoggin-nodes" }
  }
  mock_resource "google_service_account" {
    defaults = {
      email = "knoggin@proj-test.iam.gserviceaccount.com"
      name  = "projects/proj-test/serviceAccounts/knoggin@proj-test.iam.gserviceaccount.com"
    }
  }
  mock_resource "google_kms_key_ring" {
    defaults = { id = "projects/proj-test/locations/europe-west1/keyRings/knoggin" }
  }
  mock_resource "google_kms_crypto_key" {
    defaults = { id = "projects/proj-test/locations/europe-west1/keyRings/knoggin/cryptoKeys/knoggin" }
  }
  mock_resource "google_project_iam_custom_role" {
    defaults = { id = "projects/proj-test/roles/knogginLifecycleObjects" }
  }
  # A mock makes an empty list here, and the module reads its first item.
  mock_resource "google_certificate_manager_dns_authorization" {
    defaults = {
      id = "projects/proj-test/locations/global/dnsAuthorizations/knoggin"
      dns_resource_record = [{
        name = "_acme-challenge.memory.example.com."
        type = "CNAME"
        data = "0123.9.authorize.certificatemanager.goog."
      }]
    }
  }
}

mock_provider "helm" {}

variables {
  project_id            = "proj-test"
  region                = "europe-west1"
  hostname              = "memory.example.com"
  auth_issuer           = "https://auth.example.com"
  auth_web_client_id    = "knoggin-web"
  image                 = "ghcr.io/knoggin-memory/knoggin@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  chart_version         = "0.1.0"
  admin_subjects        = ["user_admin"]
  allowed_email_domains = ["example.com"]
}

run "the_release_gets_the_module_values_unchanged" {
  assert {
    condition = (
      jsonencode(yamldecode(module.release.values[0])) == jsonencode(module.knoggin.chart_values) &&
      jsonencode(yamldecode(module.release.values[1])) == jsonencode({})
    )
    error_message = "The release installs the chart with the module's values and nothing else."
  }
  assert {
    condition     = module.release.name == "knoggin" && module.release.namespace == "knoggin" && module.release.chart_version == "0.1.0"
    error_message = "The release is knoggin in the knoggin namespace, at the chart version given."
  }
}
