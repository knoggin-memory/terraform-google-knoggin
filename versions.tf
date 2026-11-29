# SPDX-License-Identifier: Apache-2.0
# Tested on Terraform and OpenTofu, the newest release and 1.8 of each; ci/pins.env
# names the exact versions.

terraform {
  required_version = ">= 1.8.0"

  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 8.11, < 9"
    }
  }
}
