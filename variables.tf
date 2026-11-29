# SPDX-License-Identifier: Apache-2.0
# The module's variables.

variable "project_id" {
  description = "The Google Cloud project. Use a project for nothing else: project-level roles reach the master key, and Workload Identity treats the same Kubernetes namespace and service account in any cluster of the project as the same identity."
  type        = string

  validation {
    condition     = length(var.project_id) > 0
    error_message = "project_id must be set."
  }
}

variable "region" {
  description = "The region of the cluster, the database, the bucket and the keys."
  type        = string

  validation {
    condition     = length(var.region) > 0
    error_message = "region must be set."
  }
}

variable "hostname" {
  description = "The public host name people and agents use, such as memory.example.com: no scheme, path or port."
  type        = string

  validation {
    condition     = can(regex("^([a-z0-9]([a-z0-9-]*[a-z0-9])?\\.)+[a-z][a-z0-9-]*[a-z0-9]$", var.hostname))
    error_message = "hostname must be a host name only, such as memory.example.com: no scheme, path or port."
  }
}

variable "auth_issuer" {
  description = "The sign-in provider's issuer URL."
  type        = string

  validation {
    condition     = startswith(var.auth_issuer, "https://")
    error_message = "auth_issuer must start with https://."
  }
}

variable "auth_web_client_id" {
  description = "The web UI's client ID at the sign-in provider."
  type        = string

  validation {
    condition     = length(var.auth_web_client_id) > 0
    error_message = "auth_web_client_id must be set."
  }
}

variable "image" {
  description = "The Knoggin image by digest: <repository>@sha256:<64 hex digits>."
  type        = string

  validation {
    condition     = can(regex("^[^@]+@sha256:[0-9a-f]{64}$", var.image))
    error_message = "image must name the image by digest: <repository>@sha256:<64 hex digits>."
  }
}

variable "admin_subjects" {
  description = "Sign-in subjects of the admins. Set this or admin_emails; subjects are recommended."
  type        = list(string)
  default     = []
}

variable "admin_emails" {
  description = "Emails of the admins. Set this or admin_subjects."
  type        = list(string)
  default     = []
}

variable "name" {
  description = "Prefix of resource names: lower-case letters, digits and hyphens, starting with a letter, at most 20 characters."
  type        = string
  default     = "knoggin"

  validation {
    condition     = can(regex("^[a-z]([a-z0-9-]{0,18}[a-z0-9])?$", var.name))
    error_message = "name must be 1 to 20 lower-case letters, digits and hyphens, start with a letter and not end with a hyphen."
  }
}

variable "labels" {
  description = "Labels for every resource that takes them."
  type        = map(string)
  default     = {}
}

variable "namespace" {
  description = "The Kubernetes namespace of the release; give the release submodule the same one."
  type        = string
  default     = "knoggin"
}

variable "release_name" {
  description = "The Helm release name; give the release submodule the same one. It fixes the names of the Kubernetes service accounts that Workload Identity trusts: <release>-router and <release>-lifecycle when the name holds \"knoggin\", else <release>-knoggin-router and <release>-knoggin-lifecycle."
  type        = string
  default     = "knoggin"
}

variable "users_namespace" {
  description = "The Kubernetes namespace of user pods."
  type        = string
  default     = "knoggin-users"
}

variable "allowed_email_domains" {
  description = "People with an email in these domains may use Knoggin. Set this, allowed_emails, or open_sign_up."
  type        = list(string)
  default     = []
}

variable "allowed_emails" {
  description = "People with these emails may use Knoggin. Set this, allowed_email_domains, or open_sign_up."
  type        = list(string)
  default     = []
}

variable "open_sign_up" {
  description = "Give everyone the sign-in provider admits an account and a container. Cannot be set together with allowed_emails or allowed_email_domains."
  type        = bool
  default     = false
}

variable "key_max_days" {
  description = "The longest lifetime a person may give an API key, in days: 1 to 3650."
  type        = number
  default     = 365

  validation {
    condition     = var.key_max_days >= 1 && var.key_max_days <= 3650 && floor(var.key_max_days) == var.key_max_days
    error_message = "key_max_days must be a whole number from 1 to 3650."
  }
}

variable "max_containers_per_user" {
  description = "The most user pods one person may have at once: their own and those of the shared apps they own. 0 turns the bound off; 1 is refused, since the smallest bound is a person's own pod and one app."
  type        = number
  default     = 6

  validation {
    condition     = floor(var.max_containers_per_user) == var.max_containers_per_user && (var.max_containers_per_user == 0 || var.max_containers_per_user >= 2)
    error_message = "max_containers_per_user must be 0, or a whole number of at least 2."
  }
}

variable "container_memory_mib" {
  description = "Memory of one user pod, in MiB; its request equals its limit."
  type        = number
  default     = 1536

  validation {
    condition     = var.container_memory_mib >= 512 && floor(var.container_memory_mib) == var.container_memory_mib
    error_message = "container_memory_mib must be a whole number of at least 512."
  }
}

variable "max_containers" {
  description = "The most user pods at once."
  type        = number
  default     = 40

  validation {
    condition     = var.max_containers >= 1 && floor(var.max_containers) == var.max_containers
    error_message = "max_containers must be a whole number of at least 1."
  }
}

variable "pool_target" {
  description = "Warm user pods to keep ready. They are billed while they wait."
  type        = number
  default     = 2

  validation {
    condition     = var.pool_target >= 0 && floor(var.pool_target) == var.pool_target
    error_message = "pool_target must be a whole number of at least 0."
  }
}

variable "retention_days" {
  description = "Days of daily snapshots to keep."
  type        = number
  default     = 7

  validation {
    condition     = var.retention_days >= 1 && var.retention_days <= 3650 && floor(var.retention_days) == var.retention_days
    error_message = "retention_days must be a whole number from 1 to 3650."
  }
}

variable "stored_bytes_per_user" {
  description = "The most one user may store, in bytes: 0 turns the limit off, otherwise at least 1048576 (1 MiB)."
  type        = number
  default     = 268435456

  validation {
    condition     = floor(var.stored_bytes_per_user) == var.stored_bytes_per_user && (var.stored_bytes_per_user == 0 || var.stored_bytes_per_user >= 1048576)
    error_message = "stored_bytes_per_user must be 0, or a whole number of at least 1048576."
  }
}

variable "stored_bytes_per_shared_app" {
  description = "The most one shared app may store, in bytes: 0 turns the limit off, otherwise at least 1048576 (1 MiB)."
  type        = number
  default     = 268435456

  validation {
    condition     = floor(var.stored_bytes_per_shared_app) == var.stored_bytes_per_shared_app && (var.stored_bytes_per_shared_app == 0 || var.stored_bytes_per_shared_app >= 1048576)
    error_message = "stored_bytes_per_shared_app must be 0, or a whole number of at least 1048576."
  }
}

variable "undelete_days" {
  description = "Days the bucket itself keeps a deleted snapshot, on top of Knoggin's 24-hour undo window. 0 turns this off. Above 0, a forgotten memory and an erased store stay in the bucket that many more days, readable only with operator credentials. Google Cloud Storage does not allow 1 to 6."
  type        = number
  default     = 0
  nullable    = false

  validation {
    condition     = floor(var.undelete_days) == var.undelete_days && (var.undelete_days == 0 || (var.undelete_days >= 7 && var.undelete_days <= 30))
    error_message = "undelete_days must be 0, or a whole number from 7 to 30."
  }
}

variable "user_node_separation" {
  description = "Run user pods on nodes of their own, so no router pod shares a node with user code. Autopilot then bills at least half a CPU per user pod."
  type        = bool
  default     = false
}

variable "master_key_rotation_days" {
  description = "Days between automatic rotations of the master key."
  type        = number
  default     = 365

  validation {
    condition     = var.master_key_rotation_days >= 1 && floor(var.master_key_rotation_days) == var.master_key_rotation_days
    error_message = "master_key_rotation_days must be a whole number of at least 1."
  }
}

variable "kms_protection_level" {
  description = "Where the master key lives: SOFTWARE or HSM."
  type        = string
  default     = "SOFTWARE"

  validation {
    condition     = contains(["SOFTWARE", "HSM"], var.kms_protection_level)
    error_message = "kms_protection_level must be SOFTWARE or HSM."
  }
}

variable "db_version" {
  description = "The Cloud SQL for PostgreSQL version."
  type        = string
  default     = "POSTGRES_17"
}

variable "db_tier" {
  description = "The Cloud SQL machine tier."
  type        = string
  default     = "db-custom-1-3840"
}

variable "db_availability" {
  description = "REGIONAL (a standby in a second zone) or ZONAL."
  type        = string
  default     = "REGIONAL"

  validation {
    condition     = contains(["REGIONAL", "ZONAL"], var.db_availability)
    error_message = "db_availability must be REGIONAL or ZONAL."
  }
}

variable "deletion_protection" {
  description = "Protect the cluster and the database from deletion."
  type        = bool
  default     = true
}

variable "release_channel" {
  description = "The GKE release channel: RAPID, REGULAR or STABLE."
  type        = string
  default     = "REGULAR"

  validation {
    condition     = contains(["RAPID", "REGULAR", "STABLE"], var.release_channel)
    error_message = "release_channel must be RAPID, REGULAR or STABLE."
  }
}

variable "network_cidrs" {
  description = "Address ranges: nodes, pods, services, and private_services (the range peered for Cloud SQL)."
  type = object({
    nodes            = string
    pods             = string
    services         = string
    private_services = string
  })
  default = {
    nodes            = "10.10.0.0/20"
    pods             = "10.32.0.0/16"
    services         = "10.40.0.0/20"
    private_services = "10.50.0.0/20"
  }

  validation {
    condition     = alltrue([for c in values(var.network_cidrs) : try(cidrhost(c, 0) == split("/", c)[0], false)])
    error_message = "Each of network_cidrs must be an IPv4 CIDR such as 10.10.0.0/20, with no host bits set."
  }
}

variable "enable_apis" {
  description = "Enable the Google APIs the module uses. Set false when another process enables them."
  type        = bool
  default     = true
}

variable "dns_zone" {
  description = "The name of a Cloud DNS managed zone. When set, the module writes the public address and certificate records there; otherwise the output dns_records lists them."
  type        = string
  default     = null
}

variable "sql_proxy_image" {
  description = "The Cloud SQL Auth Proxy image, by digest."
  type        = string
  # cloud-sql-proxy 2.28.0
  default = "gcr.io/cloud-sql-connectors/cloud-sql-proxy@sha256:e0cbea7b63455c1635d354ef456696d019dd02a5db47bf1994e849823e71ae89"

  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.sql_proxy_image))
    error_message = "sql_proxy_image must name the image by digest: <repository>@sha256:<64 hex digits>."
  }
}
