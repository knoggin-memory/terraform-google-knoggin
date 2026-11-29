# SPDX-License-Identifier: Apache-2.0
# The release submodule, planned against mock providers: nothing reaches a cluster.

mock_provider "google" {}

mock_provider "helm" {}

variables {
  values        = { image = { digest = "sha256:1111111111111111111111111111111111111111111111111111111111111111" }, users = { runtimeClassName = "gvisor" } }
  chart_version = "0.1.0"
}

run "installs_the_chart_with_the_values" {
  command = plan
  module {
    source = "./modules/release"
  }
  assert {
    condition = (
      helm_release.knoggin.repository == "oci://ghcr.io/knoggin-memory/charts" &&
      helm_release.knoggin.chart == "knoggin" &&
      helm_release.knoggin.version == "0.1.0"
    )
    error_message = "The Knoggin chart from its OCI repository, at the version given."
  }
  assert {
    condition = (
      jsonencode(yamldecode(helm_release.knoggin.values[0])) == jsonencode(var.values) &&
      jsonencode(yamldecode(helm_release.knoggin.values[1])) == jsonencode({}) &&
      length(helm_release.knoggin.values) == 2
    )
    error_message = "The values first, then the extra values, which are empty by default."
  }
  assert {
    condition = (
      helm_release.knoggin.create_namespace &&
      helm_release.knoggin.wait &&
      helm_release.knoggin.timeout == 600 &&
      helm_release.knoggin.name == "knoggin" &&
      helm_release.knoggin.namespace == "knoggin"
    )
    error_message = "The release knoggin in the namespace knoggin, made if missing, waited for up to ten minutes."
  }
}

run "follows_the_variables" {
  command = plan
  module {
    source = "./modules/release"
  }
  variables {
    extra_values = { users = { runtimeClassName = "" } }
    release_name = "memory"
    namespace    = "memory"
    repository   = "oci://registry.example.com/charts"
  }
  assert {
    condition = (
      jsonencode(yamldecode(helm_release.knoggin.values[1])) == jsonencode({ users = { runtimeClassName = "" } }) &&
      helm_release.knoggin.name == "memory" &&
      helm_release.knoggin.namespace == "memory" &&
      helm_release.knoggin.repository == "oci://registry.example.com/charts"
    )
    error_message = "The extra values come second, and the name, namespace and repository follow the variables."
  }
}
