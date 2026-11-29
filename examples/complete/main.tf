# SPDX-License-Identifier: Apache-2.0
# A complete deployment: the module builds the cluster and everything around it, and
# the release submodule installs the chart with the values it renders. The first apply
# targets module.knoggin only; the module's README gives the steps.

variable "project_id" {
  description = "A Google Cloud project used for nothing else."
  type        = string
}

variable "region" {
  description = "The region of the deployment."
  type        = string
}

variable "hostname" {
  description = "The public host name, such as memory.example.com."
  type        = string
}

variable "auth_issuer" {
  description = "The sign-in provider's issuer URL."
  type        = string
}

variable "auth_web_client_id" {
  description = "The web UI's client ID at the sign-in provider."
  type        = string
}

variable "image" {
  description = "The Knoggin image by digest."
  type        = string
}

variable "chart_version" {
  description = "The Knoggin chart version that goes with the image."
  type        = string
}

variable "admin_subjects" {
  description = "Sign-in subjects of the admins."
  type        = list(string)
}

variable "allowed_email_domains" {
  description = "People with an email in these domains may use Knoggin."
  type        = list(string)
}

provider "google" {
  project = var.project_id
  region  = var.region
}

module "knoggin" {
  source = "../.."

  project_id            = var.project_id
  region                = var.region
  hostname              = var.hostname
  auth_issuer           = var.auth_issuer
  auth_web_client_id    = var.auth_web_client_id
  image                 = var.image
  admin_subjects        = var.admin_subjects
  allowed_email_domains = var.allowed_email_domains
}

# The cluster's DNS endpoint is authorized by IAM: the token of whoever runs Terraform
# reaches it, with no bastion and no address allow list.
data "google_client_config" "this" {}

provider "helm" {
  kubernetes = {
    host  = "https://${module.knoggin.control_plane_dns}"
    token = data.google_client_config.this.access_token
  }
}

module "release" {
  source = "../../modules/release"

  values        = module.knoggin.chart_values
  chart_version = var.chart_version
}

output "cluster_name" {
  description = "The GKE cluster."
  value       = module.knoggin.cluster_name
}

output "router_service_account" {
  description = "The router's Google service account."
  value       = module.knoggin.router_service_account
}

output "lifecycle_service_account" {
  description = "The lifecycle job's Google service account."
  value       = module.knoggin.lifecycle_service_account
}

output "dns_records" {
  description = "The records the host name needs."
  value       = module.knoggin.dns_records
}

output "postgres_urls" {
  description = "The postgres_url of each Kubernetes Secret."
  value       = module.knoggin.postgres_urls
}
