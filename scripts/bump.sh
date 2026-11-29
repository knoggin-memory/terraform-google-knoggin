#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
#
# Moves the module to a Knoggin release whose image and chart were verified first
# (.github/workflows/knoggin-bump.yml verifies both, then runs this): sets the image
# default and the release submodule's chart_version default, writes the digest into
# tests/golden/chart-values.json and tests/defaults.tftest.hcl, pins
# scripts/check-render.sh to the chart's release tag, and writes the row of the next
# module version in the README's version table.
#
# The next module version is the one release-please makes: MAJOR.MINOR.0 of the Knoggin
# version when its MAJOR.MINOR differs from the module's (that needs a Release-As
# footer), else the module's next patch. Prints module=<version> and
# release_as=<version, or nothing when no footer is needed>.
#
# Usage: scripts/bump.sh <knoggin version> sha256:<64 hex> <chart version>
set -eu

usage() { echo "usage: scripts/bump.sh <knoggin version> sha256:<64 hex> <chart version>" >&2; exit 2; }
[ $# -eq 3 ] || usage
# grep below matches line by line, so a second line could hide behind a valid first one.
case "$*" in (*'
'*) echo "bump: an argument holds a line break" >&2; usage ;; esac
knoggin=$1
digest=$2
chart=$3
for v in "$knoggin" "$chart"; do
    printf '%s\n' "$v" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "bump: $v is not X.Y.Z" >&2; usage; }
done
printf '%s\n' "$digest" | grep -Eq '^sha256:[0-9a-f]{64}$' || { echo "bump: $digest is not sha256:<64 hex>" >&2; usage; }
[ "${chart%.*}" = "${knoggin%.*}" ] || { echo "bump: chart $chart and Knoggin $knoggin differ in MAJOR.MINOR" >&2; exit 2; }

cd "$(dirname "$0")/.."

# The module's released version; none before the first release.
current=$(jq -r '."." // "0.0.0"' .release-please-manifest.json)
cur_major=${current%%.*}
cur_minor=${current#*.}
cur_minor=${cur_minor%%.*}
new_major=${knoggin%%.*}
new_minor=${knoggin#*.}
new_minor=${new_minor%%.*}
if [ "$new_major" -lt "$cur_major" ] || { [ "$new_major" -eq "$cur_major" ] && [ "$new_minor" -lt "$cur_minor" ]; }; then
    echo "bump: Knoggin $knoggin is older than the module's $current; the module only moves forward" >&2
    exit 2
fi
if [ "${knoggin%.*}" = "${current%.*}" ]; then
    module="${current%.*}.$((${current##*.} + 1))"
    release_as=
else
    module="${knoggin%.*}.0"
    release_as=$module
fi

# set_default <file> <variable> <value>: the variable's default, on the line after its type.
set_default() {
    awk -v name="$2" -v value="$3" '
        $0 == "variable \"" name "\" {" { inside = 1 }
        inside && /^  default +=/ { next }
        { print }
        inside && /^  type +=/ { print "  default     = \"" value "\"" }
        inside && /^}$/ { inside = 0 }
    ' "$1" > "$1.new"
    mv "$1.new" "$1"
    grep -qxF "  default     = \"$3\"" "$1" || { echo "bump: could not set the default of $2 in $1" >&2; exit 1; }
}
set_default variables.tf image "ghcr.io/knoggin-memory/knoggin@$digest"
set_default modules/release/variables.tf chart_version "$chart"

# The digest the tests and the golden file render, everywhere it appears in them.
old=$(jq -r .image.digest tests/golden/chart-values.json)
printf '%s\n' "$old" | grep -Eq '^sha256:[0-9a-f]{64}$' || { echo "bump: no image digest in tests/golden/chart-values.json" >&2; exit 1; }
sed -i.bak "s/$old/$digest/g" tests/golden/chart-values.json tests/defaults.tftest.hcl

sed -i.bak "s/^CHART_REF=.*/CHART_REF=knoggin-$chart/" scripts/check-render.sh
grep -qx "CHART_REF=knoggin-$chart" scripts/check-render.sh || { echo "bump: no CHART_REF in scripts/check-render.sh" >&2; exit 1; }

# The new row goes on top. Rows of module versions newer than the last release were
# never released, and the next release is this one: the new row replaces them.
row="| $module | $knoggin | \`$digest\` | $chart |"
awk -v current="$current" -v row="$row" '
    function newer(a, b,    x, y, i) {
        split(a, x, "."); split(b, y, ".")
        for (i = 1; i <= 3; i++) if (x[i] + 0 != y[i] + 0) return x[i] + 0 > y[i] + 0
        return 0
    }
    { split($0, f, "|"); c = f[2]; gsub(/ /, "", c) }
    c ~ /^[0-9]+\.[0-9]+\.[0-9]+$/ && newer(c, current) { next }
    /^\| --- \| --- \| --- \| --- \|$/ && !done { print; print row; done = 1; next }
    { print }
' README.md > README.md.new
mv README.md.new README.md
grep -qxF "$row" README.md || { echo "bump: no version table in README.md" >&2; exit 1; }
rm -f tests/golden/chart-values.json.bak tests/defaults.tftest.hcl.bak scripts/check-render.sh.bak

echo "bump: module $module installs Knoggin $knoggin ($digest) with chart $chart" >&2
echo "module=$module"
echo "release_as=$release_as"
