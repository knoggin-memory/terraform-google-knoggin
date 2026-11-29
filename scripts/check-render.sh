#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
#
# Renders the Knoggin chart with the values the module renders in its tests
# (tests/golden/chart-values.json) and fails unless the chart's strict schema accepts
# them and the render holds what the module relies on: the service accounts Workload
# Identity trusts, the router Service the load balancer reaches, the database proxy as a
# native sidecar of the router and the lifecycle job, and the Google settings.
#
# Usage: scripts/check-render.sh   (needs git, helm and yq v4)
set -eu

# The chart commit the values are checked against. Once the chart has releases, this is
# the tag of the chart version the release submodule installs.
CHART_REPO=https://github.com/knoggin-memory/helm-charts.git
CHART_REF=5856298eac8c1a93d896dce4798eda25e262664b

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM

git init -q "$work/charts"
git -C "$work/charts" fetch -q --depth 1 "$CHART_REPO" "$CHART_REF"
git -C "$work/charts" -c advice.detachedHead=false checkout -q FETCH_HEAD

out="$work/rendered.yaml"
helm template knoggin "$work/charts/charts/knoggin" --namespace knoggin \
    -f "$root/tests/golden/chart-values.json" > "$out"

status=0
# expect <what> <yq expression over every rendered object that must print true>
expect() {
    if [ "$(yq eval-all "$2" "$out")" = true ]; then
        echo "ok: $1"
    else
        echo "check-render: the render lacks $1" >&2
        status=1
    fi
}

expect "the router's service account, acting as its Google service account" \
    '[select(.kind == "ServiceAccount" and .metadata.name == "knoggin-router" and (.metadata.annotations["iam.gke.io/gcp-service-account"] // "") != "")] | length == 1'
expect "the lifecycle job's service account, acting as its Google service account" \
    '[select(.kind == "ServiceAccount" and .metadata.name == "knoggin-lifecycle" and (.metadata.annotations["iam.gke.io/gcp-service-account"] // "") != "")] | length == 1'
expect "the router Service on port 8080" \
    '[select(.kind == "Service" and .metadata.name == "knoggin-router") | .spec.ports[] | select(.port == 8080)] | length == 1'
expect "the database proxy as a native sidecar of the router" \
    '[select(.kind == "Deployment" and .metadata.name == "knoggin-router") | .spec.template.spec.initContainers[] | select(.name == "cloud-sql-proxy" and .restartPolicy == "Always")] | length == 1'
expect "the database proxy as a native sidecar of the lifecycle job" \
    '[select(.kind == "CronJob" and .metadata.name == "knoggin-lifecycle") | .spec.jobTemplate.spec.template.spec.initContainers[] | select(.name == "cloud-sql-proxy" and .restartPolicy == "Always")] | length == 1'
for setting in 'provider = "cloud_kms"' 'provider = "gcs"' 'postgres_lifecycle_role = "'; do
    export SETTING="$setting"
    # shellcheck disable=SC2016 # yq, not shell.
    expect "$setting in the config" \
        '[select(.kind == "ConfigMap" and .metadata.name == "knoggin") | .data["config.toml"] | split("\n") | .[] | select(test("^" + strenv(SETTING)))] | length == 1'
done

[ "$status" -eq 0 ] && echo "check-render: the chart renders what the module relies on"
exit "$status"
