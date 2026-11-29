# SPDX-License-Identifier: Apache-2.0
# Only the Helm provider: the caller configures it for the cluster the root module made.

terraform {
  required_version = ">= 1.8.0"

  required_providers {
    helm = {
      source  = "hashicorp/helm"
      version = ">= 3.3, < 4"
    }
  }
}
