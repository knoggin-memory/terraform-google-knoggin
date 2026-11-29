# SPDX-License-Identifier: Apache-2.0
# The release submodule's variables.

variable "values" {
  description = "The chart's values: the root module's chart_values output."
  type        = any
}

variable "extra_values" {
  description = "More chart values, merged over values by Helm. They can override anything, including how user pods are fenced: changing users.* weakens their isolation."
  type        = any
  default     = {}
}

variable "chart_version" {
  description = "The Knoggin chart version to install."
  type        = string
}

variable "release_name" {
  description = "The Helm release name. Use the root module's release_name."
  type        = string
  default     = "knoggin"
}

variable "namespace" {
  description = "The release namespace. Use the root module's namespace."
  type        = string
  default     = "knoggin"
}

variable "repository" {
  description = "The OCI repository of the chart."
  type        = string
  default     = "oci://ghcr.io/knoggin-memory/charts"
}
