# SPDX-License-Identifier: Apache-2.0

terraform {
  required_version = ">= 1.8.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.11, < 9"
    }
    helm = {
      source  = "hashicorp/helm"
      version = ">= 3.3, < 4"
    }
  }
}
