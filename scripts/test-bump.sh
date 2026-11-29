#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
#
# Runs scripts/bump.sh on a copy of the tracked files and fails unless it writes what the
# knoggin-bump workflow relies on: the first bump releases MAJOR.MINOR.0 through
# Release-As, a later Knoggin patch moves the module's PATCH without one, a second bump
# before a release replaces the unreleased row, and an older Knoggin is refused.
#
# Usage: scripts/test-bump.sh   (needs git and jq)
set -eu

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
cd "$(git rev-parse --show-toplevel)"
git ls-files -z | xargs -0 tar -cf - | tar -xf - -C "$work"
cd "$work"

a=sha256:$(printf '%064d' 0 | tr 0 a)
b=sha256:$(printf '%064d' 0 | tr 0 b)
c=sha256:$(printf '%064d' 0 | tr 0 c)
status=0
# expect <what> <command...>: the command must succeed.
expect() {
    what=$1
    shift
    if "$@" > /dev/null 2>&1; then echo "ok: $what"; else echo "test-bump: $what failed" >&2; status=1; fi
}

echo '{}' > .release-please-manifest.json
out=$(scripts/bump.sh 0.1.0 "$a" 0.1.0 2> /dev/null)
expect "the first bump is 0.1.0 with Release-As" [ "$out" = "module=0.1.0
release_as=0.1.0" ]
expect "the image default" grep -qxF "  default     = \"ghcr.io/knoggin-memory/knoggin@$a\"" variables.tf
expect "the chart_version default" grep -qxF '  default     = "0.1.0"' modules/release/variables.tf
expect "the golden digest" [ "$(jq -r .image.digest tests/golden/chart-values.json)" = "$a" ]
expect "the defaults test's image" grep -qF "knoggin@$a\"" tests/defaults.tftest.hcl
expect "the chart's release tag" grep -qx 'CHART_REF=knoggin-0.1.0' scripts/check-render.sh
expect "the README row replaces the unreleased one" [ "$(grep -c '^| 0\.1\.0 |' README.md)" = 1 ]
expect "the README row" grep -qxF "| 0.1.0 | 0.1.0 | \`$a\` | 0.1.0 |" README.md

echo '{".": "0.1.0"}' > .release-please-manifest.json
out=$(scripts/bump.sh 0.1.1 "$b" 0.1.2 2> /dev/null)
expect "a Knoggin patch moves PATCH without Release-As" [ "$out" = "module=0.1.1
release_as=" ]
out=$(scripts/bump.sh 0.1.2 "$c" 0.1.3 2> /dev/null)
expect "a second bump before a release keeps the version" [ "$out" = "module=0.1.1
release_as=" ]
expect "one image default" [ "$(sed -n '/^variable "image" {/,/^}/p' variables.tf | grep -c '^  default ')" = 1 ]
expect "one chart_version default" \
    [ "$(sed -n '/^variable "chart_version" {/,/^}/p' modules/release/variables.tf | grep -c '^  default ')" = 1 ]
expect "the unreleased row is replaced, the released one kept" [ "$(grep -c '^| 0\.1\.[01] |' README.md)" = 2 ]
expect "the replacing row" grep -qxF "| 0.1.1 | 0.1.2 | \`$c\` | 0.1.3 |" README.md
if scripts/bump.sh 0.0.9 "$a" 0.0.9 > /dev/null 2>&1; then
    echo "test-bump: an older Knoggin was not refused" >&2
    status=1
else
    echo "ok: an older Knoggin is refused"
fi

[ "$status" -eq 0 ] && echo "test-bump: scripts/bump.sh writes what the bump workflow relies on"
exit "$status"
