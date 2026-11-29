#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
#
# The only way the module's tests run, locally and in CI. Every test runs against mock
# providers, with an environment cleared of every credential: nothing here can reach a
# cloud account.
#
# It checks that every test file mocks its providers and that the module makes no key or
# token a secret would come from, pins the providers for the run, then runs fmt, init,
# validate and test with the named tool from PATH.
#
# Usage: scripts/test.sh <terraform|tofu>
set -eu

tool=${1:-}
case "$tool" in
    (terraform | tofu) ;;
    (*) echo "usage: scripts/test.sh <terraform|tofu>" >&2; exit 2 ;;
esac
bin=$(command -v "$tool") || { echo "test: $tool is not on PATH" >&2; exit 2; }

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root"
# shellcheck source=ci/pins.env
. ./ci/pins.env

status=0

# Every test file mocks google, and helm too when it uses the release submodule.
for f in $(find . -name '*.tftest.hcl' -not -path '*/.terraform/*' | sort); do
    grep -q '^mock_provider "google"' "$f" || { echo "test: $f has no mock_provider \"google\""; status=1; }
    if grep -q 'modules/release' "$f" || [ "${f#./modules/release/}" != "$f" ]; then
        grep -q '^mock_provider "helm"' "$f" || { echo "test: $f uses the release submodule without mock_provider \"helm\""; status=1; }
    fi
done

# The module makes no secret: no HMAC key, no service account key, no token-minting role.
found=$(grep -rlE 'google_storage_hmac_key|google_service_account_key|serviceAccountTokenCreator|iamcredentials' \
    --include='*.tf' . | grep -v '/\.terraform/' || true)
if [ -n "$found" ]; then
    echo "test: these files name a key or token resource the module must not make:"
    printf '%s\n' "$found" | sed 's/^/  /'
    status=1
fi
[ "$status" -eq 0 ] || exit "$status"

# The folders with a versions.tf: the root module, its submodules and the example.
dirs=$(find . -name versions.tf -not -path '*/.terraform/*' -exec dirname {} \; | sort)

work=$(mktemp -d)
cleanup() {
    for d in $dirs; do
        rm -f "$d/versions_override.tf" "$d/.terraform.lock.hcl"
    done
    rm -rf "$work"
}
trap cleanup EXIT INT TERM

# Exact provider versions for this run, without a lock file.
for d in $dirs; do
    {
        echo "# Written by scripts/test.sh for one run."
        echo "terraform {"
        echo "  required_providers {"
        grep -q 'hashicorp/google' "$d/versions.tf" &&
            echo "    google = { source = \"hashicorp/google\", version = \"$GOOGLE_PROVIDER_VERSION\" }"
        grep -q 'hashicorp/helm' "$d/versions.tf" &&
            echo "    helm = { source = \"hashicorp/helm\", version = \"$HELM_PROVIDER_VERSION\" }"
        echo "  }"
        echo "}"
    } > "$d/versions_override.tf"
    rm -f "$d/.terraform.lock.hcl"
done

cache="${TEST_PLUGIN_CACHE:-$root/.tools/plugin-cache/$tool}"
mkdir -p "$cache" "$work/home"

# run <dir> <arguments...>: the tool in <dir>, with nothing of this machine's
# environment but PATH.
run() {
    dir=$1
    shift
    echo "== $tool $* ($dir)"
    (cd "$dir" && env -i PATH="$PATH" HOME="$work/home" TF_PLUGIN_CACHE_DIR="$cache" TF_IN_AUTOMATION=1 \
        GOOGLE_APPLICATION_CREDENTIALS=/dev/null CLOUDSDK_CONFIG=/nonexistent KUBECONFIG=/dev/null \
        AWS_CONFIG_FILE=/dev/null AWS_SHARED_CREDENTIALS_FILE=/dev/null AWS_EC2_METADATA_DISABLED=true \
        "$bin" "$@")
}

"$bin" version
run . fmt -check -recursive
for d in $dirs; do
    run "$d" init -backend=false -input=false
    run "$d" validate
done
for d in . examples/complete; do
    [ -d "$d" ] && run "$d" test
done
echo "test: all checks passed with $tool"
