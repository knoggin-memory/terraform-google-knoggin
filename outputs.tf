# SPDX-License-Identifier: Apache-2.0
# The module's outputs. None holds a secret.

output "chart_values" {
  description = "The Knoggin chart's values for this deployment. Give them to the release submodule as values."
  value       = local.chart_values
}

output "control_plane_dns" {
  description = "The cluster's DNS endpoint, for kubectl and the Helm provider."
  value       = google_container_cluster.this.control_plane_endpoints_config[0].dns_endpoint_config[0].endpoint
}

output "cluster_name" {
  description = "The GKE cluster."
  value       = google_container_cluster.this.name
}

output "public_ip" {
  description = "The public address of the Gateway."
  value       = google_compute_global_address.public.address
}

output "dns_records" {
  description = "The two records the host name needs: the address and the certificate's authorization. Write them yourself when dns_zone is not set."
  value       = local.dns_records
}

output "bucket" {
  description = "The snapshot bucket."
  value       = google_storage_bucket.snapshots.name
}

output "kms_master_key" {
  description = "The master key's ID."
  value       = google_kms_crypto_key.master.id
}

output "sql_connection_name" {
  description = "The database instance's connection name, for the Cloud SQL Auth Proxy."
  value       = google_sql_database_instance.this.connection_name
}

output "router_service_account" {
  description = "The router's Google service account."
  value       = google_service_account.router.email
}

output "lifecycle_service_account" {
  description = "The lifecycle job's Google service account."
  value       = google_service_account.lifecycle.email
}

output "postgres_urls" {
  description = "The postgres_url of each Kubernetes Secret. They hold no password: each workload logs in as its service account through the proxy in its own pod, which carries TLS to the database."
  value = {
    for account, email in {
      router    = google_service_account.router.email
      lifecycle = google_service_account.lifecycle.email
    } :
    account => "postgres://${urlencode(trimsuffix(email, ".gserviceaccount.com"))}@127.0.0.1:5432/${google_sql_database.knoggin.name}?sslmode=disable"
  }
}
