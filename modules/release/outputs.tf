# SPDX-License-Identifier: Apache-2.0
# The release submodule's outputs.

output "name" {
  description = "The Helm release name."
  value       = helm_release.knoggin.name
}

output "namespace" {
  description = "The release namespace."
  value       = helm_release.knoggin.namespace
}

output "chart_version" {
  description = "The chart version installed."
  value       = helm_release.knoggin.version
}

output "values" {
  description = "The two value documents given to Helm: values, then extra_values."
  value       = helm_release.knoggin.values
}
