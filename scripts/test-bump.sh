#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
#
# Runs scripts/bump.sh on a copy of the tracked files and fails unless it writes what the
# knoggin-bump workflow relies on: the first bump releases MAJOR.MINOR.0 through
# Release-As, a later Knoggin patch moves the module's PATCH without one, a new
# MAJOR.MINOR after a release gets Release-As again, a second bump before a release
# replaces the unreleased row, and a malformed argument or an older Knoggin is refused
# with nothing written. Given a tool, it then runs scripts/test.sh with it on the edited
# copy, so the module's tests pass with the defaults a bump writes.
#
# Usage: scripts/test-bump.sh [terraform|tofu]   (needs git and jq)
set -eu

tool=${1:-}
case "$tool" in
    ('' | terraform | tofu) ;;
    (*) echo "usage: scripts/test-bump.sh [terraform|tofu]" >&2; exit 2 ;;
esac

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
trap 'rm -rf "$work"; exit 130' INT
trap 'rm -rf "$work"; exit 143' TERM
cd "$(git rev-parse --show-toplevel)"
# The provider cache scripts/test.sh fills in the checkout, so a run here downloads nothing.
TEST_PLUGIN_CACHE=${TEST_PLUGIN_CACHE:-$PWD/.tools/plugin-cache/$tool}
export TEST_PLUGIN_CACHE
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
# snapshot: every file of the copy with its checksum.
snapshot() { find . -type f -exec cksum {} + | sort; }
# refuse <what> <arguments...>: scripts/bump.sh exits 2 and changes no file.
refuse() {
    what=$1
    shift
    before=$(snapshot)
    code=0
    scripts/bump.sh "$@" > /dev/null 2>&1 || code=$?
    if [ "$code" -eq 2 ] && [ "$(snapshot)" = "$before" ]; then
        echo "ok: $what is refused"
    else
        echo "test-bump: $what was not refused with nothing written (exit $code)" >&2
        status=1
    fi
}
# rows: the module versions of the README's version table, top to bottom.
rows() { awk -F'|' '/^\| [0-9]/ { gsub(/ /, "", $2); printf "%s%s", s, $2; s = " " }' README.md; }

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
refuse "an older Knoggin MINOR" 0.0.9 "$a" 0.0.9

# After the 0.1.1 release: a patch bump that is never released, then a new MINOR.
echo '{".": "0.1.1"}' > .release-please-manifest.json
out=$(scripts/bump.sh 0.1.3 "$a" 0.1.4 2> /dev/null)
expect "a Knoggin patch after a release moves PATCH" [ "$out" = "module=0.1.2
release_as=" ]
expect "the patch row goes on top" [ "$(rows)" = "0.1.2 0.1.1 0.1.0" ]
out=$(scripts/bump.sh 0.2.0 "$b" 0.2.1 2> /dev/null)
expect "a new MINOR after a release is MAJOR.MINOR.0 with Release-As" [ "$out" = "module=0.2.0
release_as=0.2.0" ]
expect "the new MINOR's row replaces the unreleased patch row, released rows kept" [ "$(rows)" = "0.2.0 0.1.1 0.1.0" ]
expect "the new MINOR's row" grep -qxF "| 0.2.0 | 0.2.0 | \`$b\` | 0.2.1 |" README.md
expect "the new MINOR's image default" grep -qxF "  default     = \"ghcr.io/knoggin-memory/knoggin@$b\"" variables.tf
expect "the new MINOR's chart_version default" grep -qxF '  default     = "0.2.1"' modules/release/variables.tf
expect "the new MINOR's golden digest" [ "$(jq -r .image.digest tests/golden/chart-values.json)" = "$b" ]
expect "the new MINOR's defaults test image" grep -qF "knoggin@$b\"" tests/defaults.tftest.hcl
expect "no old digest left in the tests" [ "$(grep -rlF "$a" tests | wc -l)" -eq 0 ]
expect "the new MINOR's chart release tag" grep -qx 'CHART_REF=knoggin-0.2.1' scripts/check-render.sh
out=$(scripts/bump.sh 0.2.1 "$c" 0.2.2 2> /dev/null)
expect "a second bump of a new MINOR before its release keeps Release-As" [ "$out" = "module=0.2.0
release_as=0.2.0" ]
expect "the second bump replaces the new MINOR's row" [ "$(rows)" = "0.2.0 0.1.1 0.1.0" ]
expect "the second bump's row" grep -qxF "| 0.2.0 | 0.2.1 | \`$c\` | 0.2.2 |" README.md

# Versions compare as numbers: 0.10 is newer than 0.2, 1.0 newer than 0.10.
echo '{".": "0.2.0"}' > .release-please-manifest.json
out=$(scripts/bump.sh 0.10.0 "$a" 0.10.0 2> /dev/null)
expect "0.10.0 after 0.2.0 is a new MINOR" [ "$out" = "module=0.10.0
release_as=0.10.0" ]
echo '{".": "0.10.0"}' > .release-please-manifest.json
out=$(scripts/bump.sh 1.0.0 "$b" 1.0.0 2> /dev/null)
expect "a new MAJOR is MAJOR.MINOR.0 with Release-As" [ "$out" = "module=1.0.0
release_as=1.0.0" ]
expect "every released row kept, newest on top" [ "$(rows)" = "1.0.0 0.10.0 0.2.0 0.1.1 0.1.0" ]

# Malformed arguments and an older MAJOR, refused before anything is written.
echo '{".": "1.0.0"}' > .release-please-manifest.json
nl='
'
refuse "a call with no argument"
refuse "a call with two arguments" 1.0.1 "$a"
refuse "a call with four arguments" 1.0.1 "$a" 1.0.1 1.0.1
# Each pair of versions has the same MAJOR.MINOR, so only the X.Y.Z check refuses it.
refuse "empty versions" "" "$a" ""
refuse "versions of two parts" 1.0 "$a" 1.1
refuse "versions of four parts" 1.0.1.1 "$a" 1.0.1.2
refuse "versions with a v" v1.0.1 "$a" v1.0.2
refuse "pre-release versions" 1.0.1-rc.1 "$a" 1.0.1-rc.2
refuse "a Knoggin version with a letter for PATCH" 1.0.x "$a" 1.0.1
refuse "a chart version with a letter for PATCH" 1.0.1 "$a" 1.0.x
refuse "a Knoggin version with a second line" "1.0.1${nl}x" "$a" 1.0.1
refuse "a chart version with a second line" 1.0.1 "$a" "1.0.1${nl}x"
refuse "a digest without sha256:" 1.0.1 "${a#sha256:}" 1.0.1
refuse "a sha512 digest" 1.0.1 "sha512:${a#sha256:}" 1.0.1
refuse "a digest of 63 hex digits" 1.0.1 "${a%a}" 1.0.1
refuse "a digest of 65 hex digits" 1.0.1 "${a}a" 1.0.1
refuse "a digest in capitals" 1.0.1 "sha256:$(printf '%064d' 0 | tr 0 A)" 1.0.1
refuse "a digest with a second line" 1.0.1 "$a${nl}x" 1.0.1
refuse "a chart of another MAJOR.MINOR" 1.1.0 "$a" 1.0.3
refuse "an older Knoggin MAJOR" 0.11.0 "$a" 0.11.0

# The module's own tests, on the copy as the last bump left it.
if [ -n "$tool" ]; then
    if scripts/test.sh "$tool"; then
        echo "ok: the module's tests pass after the bump"
    else
        echo "test-bump: the module's tests fail after the bump" >&2
        status=1
    fi
fi

[ "$status" -eq 0 ] && echo "test-bump: scripts/bump.sh writes what the bump workflow relies on"
exit "$status"
