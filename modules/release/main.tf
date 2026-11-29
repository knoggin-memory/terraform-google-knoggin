# SPDX-License-Identifier: Apache-2.0
# Installs the Knoggin chart. Helm merges the two value documents deeply, in order, so
# extra_values wins over values.

resource "helm_release" "knoggin" {
  name             = var.release_name
  namespace        = var.namespace
  repository       = var.repository
  chart            = "knoggin"
  version          = var.chart_version
  values           = [yamlencode(var.values), yamlencode(var.extra_values)]
  create_namespace = true
  wait             = true
  timeout          = 600
}
