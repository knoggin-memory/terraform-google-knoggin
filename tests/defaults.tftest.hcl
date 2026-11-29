# SPDX-License-Identifier: Apache-2.0
# The module with its defaults, applied against a mock provider: nothing reaches Google
# Cloud and no credential is needed.

mock_provider "google" {
  mock_data "google_project" {
    defaults = { number = "123456789012" }
  }
}

# A mock gives every resource of a type the same generated values, so each identity and
# key gets its own realistic ones; otherwise "only the router" checks would pass by
# accident.
override_resource {
  target = google_service_account.router
  values = {
    email = "knoggin-router@proj-test.iam.gserviceaccount.com"
    name  = "projects/proj-test/serviceAccounts/knoggin-router@proj-test.iam.gserviceaccount.com"
  }
}

override_resource {
  target = google_service_account.lifecycle
  values = {
    email = "knoggin-lifecycle@proj-test.iam.gserviceaccount.com"
    name  = "projects/proj-test/serviceAccounts/knoggin-lifecycle@proj-test.iam.gserviceaccount.com"
  }
}

override_resource {
  target = google_service_account.nodes
  values = {
    email = "knoggin-nodes@proj-test.iam.gserviceaccount.com"
    name  = "projects/proj-test/serviceAccounts/knoggin-nodes@proj-test.iam.gserviceaccount.com"
  }
}

override_resource {
  target = google_kms_key_ring.this
  values = { id = "projects/proj-test/locations/europe-west1/keyRings/knoggin" }
}

override_resource {
  target = google_kms_crypto_key.master
  values = { id = "projects/proj-test/locations/europe-west1/keyRings/knoggin/cryptoKeys/knoggin-master" }
}

override_resource {
  target = google_kms_crypto_key.gke_secrets
  values = { id = "projects/proj-test/locations/europe-west1/keyRings/knoggin/cryptoKeys/knoggin-gke-secrets" }
}

override_resource {
  target = google_project_iam_custom_role.lifecycle_objects
  values = { id = "projects/proj-test/roles/knogginLifecycleObjects" }
}

override_resource {
  target = google_compute_network.this
  values = { id = "projects/proj-test/global/networks/knoggin" }
}

override_resource {
  target = google_compute_subnetwork.nodes
  values = { id = "projects/proj-test/regions/europe-west1/subnetworks/knoggin-nodes" }
}

override_resource {
  target = google_compute_global_address.public
  values = { address = "203.0.113.10" }
}

override_resource {
  target = google_certificate_manager_dns_authorization.this
  values = {
    id = "projects/proj-test/locations/global/dnsAuthorizations/knoggin"
    dns_resource_record = [{
      name = "_acme-challenge.memory.example.com."
      type = "CNAME"
      data = "0123.9.authorize.certificatemanager.goog."
    }]
  }
}

override_resource {
  target = google_sql_database_instance.this
  values = { connection_name = "proj-test:europe-west1:knoggin" }
}

variables {
  project_id            = "proj-test"
  region                = "europe-west1"
  hostname              = "memory.example.com"
  auth_issuer           = "https://auth.example.com"
  auth_web_client_id    = "knoggin-web"
  image                 = "ghcr.io/knoggin-memory/knoggin@sha256:1111111111111111111111111111111111111111111111111111111111111111"
  admin_subjects        = ["user_admin"]
  allowed_email_domains = ["example.com"]
}

run "cluster" {
  assert {
    condition = (
      google_container_cluster.this.enable_autopilot &&
      google_container_cluster.this.location == "europe-west1" &&
      one(google_container_cluster.this.private_cluster_config).enable_private_nodes
    )
    error_message = "An Autopilot cluster in the region, with private nodes."
  }
  assert {
    condition = (
      one(one(google_container_cluster.this.control_plane_endpoints_config).dns_endpoint_config).allow_external_traffic &&
      one(one(google_container_cluster.this.control_plane_endpoints_config).ip_endpoints_config).enabled == false
    )
    error_message = "The control plane is reached by its DNS endpoint only, with no IP endpoint."
  }
  assert {
    condition = (
      one(google_container_cluster.this.database_encryption).state == "ENCRYPTED" &&
      one(google_container_cluster.this.database_encryption).key_name == google_kms_crypto_key.gke_secrets.id
    )
    error_message = "Kubernetes Secrets are encrypted with the deployment's own key."
  }
  assert {
    condition = (
      one(google_container_cluster.this.gateway_api_config).channel == "CHANNEL_STANDARD" &&
      one(google_container_cluster.this.release_channel).channel == "REGULAR" &&
      one(one(google_container_cluster.this.cluster_autoscaling).auto_provisioning_defaults).service_account == google_service_account.nodes.email &&
      google_container_cluster.this.deletion_protection
    )
    error_message = "Gateway API on, the release channel from the variable, the nodes' own service account, deletion protection on."
  }
  assert {
    condition     = google_project_iam_member.nodes.role == "roles/container.defaultNodeServiceAccount" && google_project_iam_member.nodes.member == "serviceAccount:${google_service_account.nodes.email}"
    error_message = "The nodes' service account has the default node role and nothing else."
  }
}

run "cluster_follows_the_variables" {
  variables {
    release_channel     = "STABLE"
    deletion_protection = false
  }
  assert {
    condition = (
      one(google_container_cluster.this.release_channel).channel == "STABLE" &&
      !google_container_cluster.this.deletion_protection &&
      !google_sql_database_instance.this.deletion_protection &&
      !one(google_sql_database_instance.this.settings).deletion_protection_enabled
    )
    error_message = "The release channel and both deletion protections follow the variables."
  }
}

run "network" {
  assert {
    condition = (
      google_compute_network.this.auto_create_subnetworks == false &&
      google_compute_subnetwork.nodes.private_ip_google_access &&
      toset([for r in google_compute_subnetwork.nodes.secondary_ip_range : r.range_name]) == toset(["pods", "services"])
    )
    error_message = "A network of its own; the node subnet reaches Google's APIs privately and has the pod and service ranges."
  }
  assert {
    condition     = google_compute_router_nat.this.source_subnetwork_ip_ranges_to_nat == "ALL_SUBNETWORKS_ALL_IP_RANGES"
    error_message = "The NAT covers every range."
  }
  assert {
    condition = (
      google_service_networking_connection.this.deletion_policy == "ABANDON" &&
      google_compute_global_address.private_services.purpose == "VPC_PEERING" &&
      google_compute_global_address.private_services.address == "10.50.0.0" &&
      google_compute_global_address.private_services.prefix_length == 20
    )
    error_message = "The range peered for Cloud SQL, and a connection that is abandoned on destroy."
  }
}

run "database" {
  assert {
    condition = (
      one(one(google_sql_database_instance.this.settings).ip_configuration).ipv4_enabled == false &&
      one(one(google_sql_database_instance.this.settings).ip_configuration).private_network == google_compute_network.this.id &&
      one(one(google_sql_database_instance.this.settings).ip_configuration).ssl_mode == "TRUSTED_CLIENT_CERTIFICATE_REQUIRED"
    )
    error_message = "No public address; the private network; only connections with a trusted client certificate."
  }
  assert {
    condition = [
      for f in one(google_sql_database_instance.this.settings).database_flags : f.value if f.name == "cloudsql.iam_authentication"
    ] == ["on"]
    error_message = "IAM database login is on."
  }
  assert {
    condition = (
      one(one(google_sql_database_instance.this.settings).backup_configuration).enabled &&
      one(one(google_sql_database_instance.this.settings).backup_configuration).point_in_time_recovery_enabled &&
      one(one(google_sql_database_instance.this.settings).insights_config).query_insights_enabled == false &&
      google_sql_database_instance.this.deletion_protection &&
      one(google_sql_database_instance.this.settings).deletion_protection_enabled
    )
    error_message = "Backups and point-in-time recovery on, query insights off, both deletion protections on."
  }
  assert {
    condition = alltrue([
      for u in [google_sql_user.router, google_sql_user.lifecycle] : u.type == "CLOUD_IAM_SERVICE_ACCOUNT" && u.deletion_policy == "ABANDON"
    ])
    error_message = "Both database users are IAM service account users, abandoned on destroy."
  }
  assert {
    condition = (
      google_sql_user.router.name == "knoggin-router@proj-test.iam" &&
      google_sql_user.lifecycle.name == "knoggin-lifecycle@proj-test.iam" &&
      jsonencode(google_sql_user.router.database_roles) == jsonencode(["cloudsqlsuperuser"]) &&
      length(coalesce(google_sql_user.lifecycle.database_roles, [])) == 0
    )
    error_message = "The router's database roles are exactly cloudsqlsuperuser; the lifecycle user has none."
  }
}

run "bucket" {
  assert {
    condition = (
      google_storage_bucket.snapshots.name == "proj-test-knoggin-snapshots" &&
      google_storage_bucket.snapshots.location == "EUROPE-WEST1" &&
      google_storage_bucket.snapshots.uniform_bucket_level_access &&
      google_storage_bucket.snapshots.public_access_prevention == "enforced" &&
      google_storage_bucket.snapshots.force_destroy == false &&
      one(google_storage_bucket.snapshots.versioning).enabled == false
    )
    error_message = "Uniform access, public access prevented, no forced destroy, versioning off, in the region."
  }
  assert {
    condition     = one(google_storage_bucket.snapshots.soft_delete_policy).retention_duration_seconds == 0
    error_message = "Soft delete is written, and off by default."
  }
  assert {
    condition = (
      length(google_storage_bucket.snapshots.lifecycle_rule) == 1 &&
      one(google_storage_bucket.snapshots.lifecycle_rule[0].action).type == "AbortIncompleteMultipartUpload" &&
      one(google_storage_bucket.snapshots.lifecycle_rule[0].condition).age == 1
    )
    error_message = "The one lifecycle rule drops unfinished uploads after a day; none deletes by age."
  }
}

run "bucket_keeps_deleted_snapshots_for_undelete_days" {
  variables {
    undelete_days = 14
  }
  assert {
    condition     = one(google_storage_bucket.snapshots.soft_delete_policy).retention_duration_seconds == 14 * 86400
    error_message = "Soft delete keeps a deleted snapshot for undelete_days."
  }
}

run "bucket_rights" {
  assert {
    condition = toset([
      for m in [google_storage_bucket_iam_member.router_create, google_storage_bucket_iam_member.router_read, google_storage_bucket_iam_member.lifecycle] :
      m.role if m.member == "serviceAccount:${google_service_account.router.email}"
    ]) == toset(["roles/storage.objectCreator", "roles/storage.objectViewer"])
    error_message = "The router may create and read objects, and nothing else in the bucket."
  }
  assert {
    condition = (
      toset(google_project_iam_custom_role.lifecycle_objects.permissions) == toset(["storage.objects.list", "storage.objects.delete"]) &&
      google_project_iam_custom_role.lifecycle_objects.role_id == "knogginLifecycleObjects"
    )
    error_message = "The lifecycle role may list and delete objects, and nothing else."
  }
  assert {
    condition = [
      for m in [google_storage_bucket_iam_member.router_create, google_storage_bucket_iam_member.router_read, google_storage_bucket_iam_member.lifecycle] :
      m.member if m.role == google_project_iam_custom_role.lifecycle_objects.id
    ] == ["serviceAccount:${google_service_account.lifecycle.email}"]
    error_message = "Only the lifecycle account has the deleting role."
  }
}

run "keys" {
  assert {
    condition = (
      google_kms_crypto_key.master.rotation_period == "31536000s" &&
      google_kms_crypto_key.gke_secrets.rotation_period == "31536000s" &&
      google_kms_crypto_key.master.deletion_policy == "PREVENT" &&
      google_kms_crypto_key.gke_secrets.deletion_policy == "PREVENT" &&
      one(google_kms_crypto_key.master.version_template).protection_level == "SOFTWARE" &&
      one(google_kms_crypto_key.master.version_template).algorithm == "GOOGLE_SYMMETRIC_ENCRYPTION"
    )
    error_message = "Both keys rotate yearly and cannot be destroyed through Terraform."
  }
  assert {
    condition = jsonencode(jsondecode(google_kms_crypto_key_iam_policy.master.policy_data)) == jsonencode({
      bindings = [{ members = ["serviceAccount:knoggin-router@proj-test.iam.gserviceaccount.com"], role = "roles/cloudkms.cryptoKeyEncrypterDecrypter" }]
    })
    error_message = "The router is the only principal on the master key."
  }
  assert {
    condition = jsonencode(jsondecode(google_kms_crypto_key_iam_policy.gke_secrets.policy_data)) == jsonencode({
      bindings = [{ members = ["serviceAccount:service-123456789012@container-engine-robot.iam.gserviceaccount.com"], role = "roles/cloudkms.cryptoKeyEncrypterDecrypter" }]
    })
    error_message = "Only the GKE service agent may use the Secrets key."
  }
  assert {
    condition = !anytrue([
      for p in [google_kms_crypto_key_iam_policy.master.policy_data, google_kms_crypto_key_iam_policy.gke_secrets.policy_data] :
      strcontains(p, google_service_account.lifecycle.email)
    ])
    error_message = "No key policy names the lifecycle account."
  }
}

run "master_key_follows_the_variables" {
  variables {
    master_key_rotation_days = 90
    kms_protection_level     = "HSM"
  }
  assert {
    condition = (
      google_kms_crypto_key.master.rotation_period == "7776000s" &&
      one(google_kms_crypto_key.master.version_template).protection_level == "HSM"
    )
    error_message = "The master key's rotation and protection level follow the variables."
  }
}

run "identities" {
  assert {
    condition = toset([
      for m in [google_service_account_iam_member.router_workload, google_service_account_iam_member.lifecycle_workload] :
      jsonencode([m.service_account_id, m.role, m.member])
      ]) == toset([
      jsonencode([google_service_account.router.name, "roles/iam.workloadIdentityUser", "serviceAccount:proj-test.svc.id.goog[knoggin/knoggin-router]"]),
      jsonencode([google_service_account.lifecycle.name, "roles/iam.workloadIdentityUser", "serviceAccount:proj-test.svc.id.goog[knoggin/knoggin-lifecycle]"]),
    ])
    error_message = "Exactly the router's and the lifecycle job's Kubernetes service accounts act as their Google accounts."
  }
  assert {
    condition = !anytrue([
      for m in [google_service_account_iam_member.router_workload, google_service_account_iam_member.lifecycle_workload] :
      strcontains(m.member, "knoggin-users")
    ])
    error_message = "Nothing in the users namespace gets a Google identity."
  }
  assert {
    condition = toset([for k, m in google_project_iam_member.database : jsonencode([m.role, m.member])]) == toset(flatten([
      for email in [google_service_account.router.email, google_service_account.lifecycle.email] : [
        for role in ["roles/cloudsql.client", "roles/cloudsql.instanceUser"] : jsonencode([role, "serviceAccount:${email}"])
      ]
    ]))
    error_message = "The router and the lifecycle account may connect to and log in to the database, and have no other project role."
  }
}

run "no_secret_is_made" {
  assert {
    condition = toset(keys(google_project_service.this)) == toset([
      "container.googleapis.com", "sqladmin.googleapis.com", "servicenetworking.googleapis.com", "cloudkms.googleapis.com",
      "storage.googleapis.com", "certificatemanager.googleapis.com", "compute.googleapis.com",
    ])
    error_message = "Exactly the APIs the module uses; not the credentials API that mints tokens and signs blobs."
  }
  assert {
    condition     = alltrue([for s in google_project_service.this : s.disable_on_destroy == false])
    error_message = "No API is turned off on destroy."
  }
}

run "edge_without_a_zone" {
  assert {
    condition = (
      google_certificate_manager_certificate_map_entry.this.hostname == "memory.example.com" &&
      jsonencode(one(google_certificate_manager_certificate.this.managed).domains) == jsonencode(["memory.example.com"]) &&
      google_compute_ssl_policy.this.min_tls_version == "TLS_1_2" &&
      google_compute_ssl_policy.this.profile == "MODERN"
    )
    error_message = "A managed certificate for the host name, and TLS 1.2 at least."
  }
  assert {
    condition = length(google_dns_record_set.this) == 0 && jsonencode(output.dns_records) == jsonencode({
      address     = { name = "memory.example.com.", type = "A", rrdatas = ["203.0.113.10"] }
      certificate = { name = "_acme-challenge.memory.example.com.", type = "CNAME", rrdatas = ["0123.9.authorize.certificatemanager.goog."] }
    })
    error_message = "With no zone the module writes no record and lists both for the operator."
  }
}

run "edge_with_a_zone" {
  variables {
    dns_zone = "example-com"
  }
  assert {
    condition = (
      toset(keys(google_dns_record_set.this)) == toset(["address", "certificate"]) &&
      alltrue([for r in google_dns_record_set.this : r.managed_zone == "example-com"]) &&
      contains(keys(google_project_service.this), "dns.googleapis.com")
    )
    error_message = "With a zone the module writes both records there and enables the DNS API."
  }
}

run "postgres_urls" {
  assert {
    condition = output.postgres_urls == {
      router    = "postgres://knoggin-router%40proj-test.iam@127.0.0.1:5432/knoggin?sslmode=disable"
      lifecycle = "postgres://knoggin-lifecycle%40proj-test.iam@127.0.0.1:5432/knoggin?sslmode=disable"
    }
    error_message = "Each workload reaches the proxy in its own pod, as its service account, with no password."
  }
}

run "outputs" {
  assert {
    condition = (
      output.bucket == "proj-test-knoggin-snapshots" &&
      output.kms_master_key == google_kms_crypto_key.master.id &&
      output.sql_connection_name == "proj-test:europe-west1:knoggin" &&
      output.router_service_account == "knoggin-router@proj-test.iam.gserviceaccount.com" &&
      output.lifecycle_service_account == "knoggin-lifecycle@proj-test.iam.gserviceaccount.com" &&
      output.public_ip == "203.0.113.10" &&
      output.cluster_name == "knoggin"
    )
    error_message = "The outputs name the deployment's resources."
  }
}

run "labels" {
  variables {
    labels = { team = "memory" }
  }
  assert {
    condition = alltrue([
      for l in [
        google_compute_global_address.private_services.labels,
        google_compute_global_address.public.labels,
        google_storage_bucket.snapshots.labels,
        google_kms_crypto_key.master.labels,
        google_kms_crypto_key.gke_secrets.labels,
        google_certificate_manager_dns_authorization.this.labels,
        google_certificate_manager_certificate_map.this.labels,
        google_certificate_manager_certificate_map_entry.this.labels,
        google_container_cluster.this.resource_labels,
        one(google_sql_database_instance.this.settings).user_labels,
        google_certificate_manager_certificate.this.labels,
      ] : jsonencode(l) == jsonencode({ team = "memory" })
    ])
    error_message = "Every resource that takes labels carries var.labels."
  }
}

run "identities_follow_the_chart_names" {
  variables {
    namespace    = "memory"
    release_name = "memory"
  }
  assert {
    condition = (
      google_service_account_iam_member.router_workload.member == "serviceAccount:proj-test.svc.id.goog[memory/memory-knoggin-router]" &&
      google_service_account_iam_member.lifecycle_workload.member == "serviceAccount:proj-test.svc.id.goog[memory/memory-knoggin-lifecycle]"
    )
    error_message = "A release name without \"knoggin\" names the chart's service accounts <release>-knoggin-router and <release>-knoggin-lifecycle."
  }
  assert {
    condition = (
      jsonencode([for o in output.chart_values.extraObjects : o.spec.targetRef.name if try(o.spec.targetRef.kind, "") == "Service"]) == jsonencode(["memory-knoggin-router", "memory-knoggin-router"]) &&
      jsonencode(output.chart_values.httpRoute.parentRefs) == jsonencode([{ name = "memory" }])
    )
    error_message = "The load balancer policies name the chart's router Service, and the route names the Gateway."
  }
}

run "identities_follow_a_release_name_with_knoggin" {
  variables {
    release_name = "team-knoggin"
  }
  assert {
    condition = (
      google_service_account_iam_member.router_workload.member == "serviceAccount:proj-test.svc.id.goog[knoggin/team-knoggin-router]" &&
      google_service_account_iam_member.lifecycle_workload.member == "serviceAccount:proj-test.svc.id.goog[knoggin/team-knoggin-lifecycle]"
    )
    error_message = "A release name with \"knoggin\" names the chart's service accounts <release>-router and <release>-lifecycle."
  }
}

run "identities_follow_a_long_release_name" {
  variables {
    release_name = "this-release-name-is-cut-to-forty-one-cha-x"
  }
  assert {
    condition = (
      google_service_account_iam_member.router_workload.member == "serviceAccount:proj-test.svc.id.goog[knoggin/this-release-name-is-cut-to-forty-one-cha-router]" &&
      google_service_account_iam_member.lifecycle_workload.member == "serviceAccount:proj-test.svc.id.goog[knoggin/this-release-name-is-cut-to-forty-one-cha-lifecycle]"
    )
    error_message = "The chart cuts its base name to 42 characters and drops a hyphen left at the end; Workload Identity follows."
  }
}

run "chart_values" {
  assert {
    condition = (
      output.chart_values.users.runtimeClassName == "gvisor" &&
      output.chart_values.users.cpu.requestMillis == 231 &&
      output.chart_values.users.cpu.limitMillis == 1000 &&
      !contains(keys(output.chart_values.users), "nodeSelector") &&
      !contains(keys(output.chart_values.users), "tolerations") &&
      jsonencode(output.chart_values.users.namespace) == jsonencode({ create = true, name = "knoggin-users" })
    )
    error_message = "User pods run under gVisor in their own namespace, on nodes they may share, with the 231 millicores Autopilot gives 1536 MiB."
  }
  assert {
    condition = (
      output.chart_values.router.serviceAccount.annotations["iam.gke.io/gcp-service-account"] == google_service_account.router.email &&
      output.chart_values.lifecycle.serviceAccount.annotations["iam.gke.io/gcp-service-account"] == google_service_account.lifecycle.email
    )
    error_message = "The router and the lifecycle job act as their own Google service accounts."
  }
  assert {
    condition = (
      jsonencode(output.chart_values.server.trustedProxies) == jsonencode(["35.191.0.0/16", "130.211.0.0/22"]) &&
      output.chart_values.server.publicUrl == "https://memory.example.com" &&
      output.chart_values.containers.memoryMib == 1536 &&
      output.chart_values.containers.max == 40 &&
      output.chart_values.containers.poolTarget == 2 &&
      output.chart_values.image.repository == "ghcr.io/knoggin-memory/knoggin" &&
      output.chart_values.image.digest == "sha256:1111111111111111111111111111111111111111111111111111111111111111"
    )
    error_message = "Google's front ends are trusted; the address, sizes and image follow the variables."
  }
  assert {
    condition = (
      output.chart_values.keys.provider == "cloud_kms" &&
      output.chart_values.keys.cloudKmsKey == google_kms_crypto_key.master.id &&
      output.chart_values.storage.provider == "gcs" &&
      output.chart_values.storage.bucket == google_storage_bucket.snapshots.name &&
      output.chart_values.state.backend == "postgres" &&
      output.chart_values.state.postgresLifecycleRole == google_sql_user.lifecycle.name
    )
    error_message = "The master key in Cloud KMS, snapshots in the bucket, state in Postgres, and the lifecycle login that the router grants."
  }
  assert {
    condition = alltrue([
      for s in [output.chart_values.router.sidecars, output.chart_values.lifecycle.sidecars] :
      length(s) == 1 && s[0].name == "cloud-sql-proxy" && s[0].args[length(s[0].args) - 1] == "proj-test:europe-west1:knoggin" && s[0].image == var.sql_proxy_image
    ])
    error_message = "The router and the lifecycle job each run the database proxy for this instance."
  }
  assert {
    condition = (
      output.chart_values.retention.days == 7 &&
      output.chart_values.limits.storedBytesPerUser == 268435456 &&
      output.chart_values.limits.storedBytesPerSharedApp == 268435456 &&
      jsonencode(output.chart_values.auth.allowedEmailDomains) == jsonencode(["example.com"]) &&
      jsonencode(output.chart_values.auth.allowedEmails) == jsonencode([]) &&
      jsonencode(output.chart_values.router.extraEnv) == jsonencode([
        { name = "KNOGGIN_AUTH__OPEN_SIGN_UP", value = "false" },
        { name = "KNOGGIN_CONTAINERS__MAX_PER_USER", value = "6" },
        { name = "KNOGGIN_LIMITS__KEY_MAX_DAYS", value = "365" },
      ]) &&
      !contains(keys(output.chart_values.lifecycle), "extraEnv")
    )
    error_message = "Retention, the storage allowances and who may sign in go through the chart's values; open sign-up, containers per user and key lifetime through the router's environment."
  }
  assert {
    condition = !anytrue([
      for s in ["password", "secret_access_key", "private_key", "GOOG1"] : strcontains(jsonencode(output.chart_values), s)
    ])
    error_message = "The chart values hold no secret."
  }
  assert {
    condition = (
      jsonencode([for o in output.chart_values.extraObjects : o.kind]) == jsonencode(["Gateway", "GCPBackendPolicy", "HealthCheckPolicy", "GCPGatewayPolicy"]) &&
      output.chart_values.extraObjects[0].metadata.annotations["networking.gke.io/certmap"] == google_certificate_manager_certificate_map.this.name &&
      output.chart_values.extraObjects[0].spec.addresses[0].value == google_compute_global_address.public.name &&
      output.chart_values.extraObjects[1].spec.targetRef.name == "knoggin-router" &&
      output.chart_values.extraObjects[1].spec.default.logging.enabled == false &&
      output.chart_values.extraObjects[3].spec.default.sslPolicy == google_compute_ssl_policy.this.name &&
      jsonencode(output.chart_values.httpRoute.hostnames) == jsonencode(["memory.example.com"])
    )
    error_message = "The Gateway uses the module's certificate map, address and SSL policy, and the load balancer logs no request."
  }
}

run "chart_values_with_user_nodes" {
  variables {
    user_node_separation = true
  }
  assert {
    condition = (
      jsonencode(output.chart_values.users.nodeSelector) == jsonencode({ "knoggin.dev/pool" = "users" }) &&
      jsonencode(output.chart_values.users.tolerations) == jsonencode([{ key = "knoggin.dev/pool", operator = "Equal", value = "users", effect = "NoSchedule" }]) &&
      output.chart_values.users.cpu.requestMillis == 500
    )
    error_message = "With nodes of their own, user pods carry the pool's selector and toleration, and the 500 millicores Autopilot gives them."
  }
}

run "chart_values_follow_the_variables" {
  variables {
    container_memory_mib        = 4096
    max_containers              = 12
    pool_target                 = 0
    retention_days              = 30
    stored_bytes_per_user       = 0
    stored_bytes_per_shared_app = 1048576
    allowed_email_domains       = []
    open_sign_up                = true
    max_containers_per_user     = 0
    key_max_days                = 30
    users_namespace             = "memory-users"
  }
  assert {
    condition = (
      output.chart_values.users.cpu.requestMillis == 616 &&
      output.chart_values.containers.memoryMib == 4096 &&
      output.chart_values.containers.max == 12 &&
      output.chart_values.containers.poolTarget == 0 &&
      output.chart_values.retention.days == 30 &&
      output.chart_values.limits.storedBytesPerUser == 0 &&
      output.chart_values.limits.storedBytesPerSharedApp == 1048576 &&
      output.chart_values.users.namespace.name == "memory-users" &&
      jsonencode(output.chart_values.auth.allowedEmailDomains) == jsonencode([]) &&
      jsonencode(output.chart_values.router.extraEnv) == jsonencode([
        { name = "KNOGGIN_AUTH__OPEN_SIGN_UP", value = "true" },
        { name = "KNOGGIN_CONTAINERS__MAX_PER_USER", value = "0" },
        { name = "KNOGGIN_LIMITS__KEY_MAX_DAYS", value = "30" },
      ])
    )
    error_message = "The CPU request follows the memory, and the sizes, retention, allowances and sign-in settings follow the variables."
  }
}

run "chart_values_match_the_golden_file" {
  assert {
    condition     = jsonencode(jsondecode(file("tests/golden/chart-values.json"))) == jsonencode(output.chart_values)
    error_message = "The chart values differ from tests/golden/chart-values.json, which the chart repository and scripts/check-render.sh render. If the change is meant, write this into the file: ${jsonencode(output.chart_values)}"
  }
}
