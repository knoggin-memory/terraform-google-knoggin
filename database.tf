# SPDX-License-Identifier: Apache-2.0
# Cloud SQL for PostgreSQL on a private address. The router and the lifecycle job log in
# as their Google service accounts through the Cloud SQL Auth Proxy, so no database
# password exists.

resource "google_sql_database_instance" "this" {
  project             = var.project_id
  name                = var.name
  region              = var.region
  database_version    = var.db_version
  deletion_protection = var.deletion_protection

  settings {
    edition                     = "ENTERPRISE"
    tier                        = var.db_tier
    availability_type           = var.db_availability
    deletion_protection_enabled = var.deletion_protection
    user_labels                 = var.labels

    ip_configuration {
      ipv4_enabled    = false
      private_network = google_compute_network.this.id
      ssl_mode        = "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    }

    database_flags {
      name  = "cloudsql.iam_authentication"
      value = "on"
    }

    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
      transaction_log_retention_days = 7
    }

    # Query texts can carry what people search for.
    insights_config {
      query_insights_enabled = false
    }
  }

  depends_on = [google_service_networking_connection.this]
}

resource "google_sql_database" "knoggin" {
  project  = var.project_id
  name     = "knoggin"
  instance = google_sql_database_instance.this.name
}

# Database users for the two service accounts. Abandoned on destroy: a user that holds
# grants cannot be deleted through the API.
resource "google_sql_user" "router" {
  project         = var.project_id
  instance        = google_sql_database_instance.this.name
  name            = trimsuffix(google_service_account.router.email, ".gserviceaccount.com")
  type            = "CLOUD_IAM_SERVICE_ACCOUNT"
  deletion_policy = "ABANDON"
  # The router creates and owns the state table.
  database_roles = ["cloudsqlsuperuser"]
}

resource "google_sql_user" "lifecycle" {
  project         = var.project_id
  instance        = google_sql_database_instance.this.name
  name            = trimsuffix(google_service_account.lifecycle.email, ".gserviceaccount.com")
  type            = "CLOUD_IAM_SERVICE_ACCOUNT"
  deletion_policy = "ABANDON"
  # No role: the router grants it what the lifecycle job needs.
}
