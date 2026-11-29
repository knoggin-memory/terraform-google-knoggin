<!-- SPDX-License-Identifier: Apache-2.0 -->
# Contributing

Changes come as pull requests against `main`. The check `ci-ok` must pass.

## Sign-off

Every commit carries a `Signed-off-by` line (`git commit -s`), certifying the
[Developer Certificate of Origin](https://developercertificate.org/). CI checks it.

## Running the tests

Tests run only through the wrapper, one tool at a time:

```sh
scripts/test.sh terraform
scripts/test.sh tofu
```

The tool on your PATH must be one of the versions `ci/pins.env` names. The wrapper
refuses a test file of any kind (`.tftest.hcl`, `.tftest.json`, `.tofutest.hcl`,
`.tofutest.json`) without a real top-level `mock_provider "google"`, with an alias on it, or with a
`provider` block. It runs the tool with an environment cleared of every credential
(`GOOGLE_APPLICATION_CREDENTIALS=/dev/null`, `CLOUDSDK_CONFIG=/nonexistent`,
`KUBECONFIG=/dev/null` and the AWS equivalents), pins the provider versions of
`ci/pins.env` for the run, and runs `fmt`, `init`, `validate` and `test`. Every test
mocks its providers; the wrapper refuses a test file that does not. Never run `plan` or
`apply` against a real project while working on the module.

CI runs the wrapper on four cells: the newest release and 1.8 of Terraform and of
OpenTofu, at the versions in `ci/pins.env`. It also runs `scripts/check-references.sh`,
shellcheck, actionlint and zizmor.

## The chart values

`values.tf` renders the chart's values. `tests/golden/chart-values.json` holds what they
render to in `tests/defaults.tftest.hcl`, and a test fails when they differ; its message
prints the new JSON. `scripts/check-render.sh` (needs Helm and yq) renders the chart, at
the commit it pins, with that file, and checks the objects the module relies on. The chart
repository keeps a copy of the file, under a comment header, as
`charts/knoggin/ci/gke-values.yaml`, and the script fails unless the copy at the pinned
commit matches: change both together, then pin the chart commit that holds the new copy.

## Rules for changes

- Every file that can hold a comment starts with `SPDX-License-Identifier: Apache-2.0`.
- Comments, docs, test names and commit messages describe behaviour and stand alone.
- Every new tool, provider, image or action is at least seven days old when pinned, by
  checksum, digest or commit.
- The module never makes a secret: no HMAC key, no service account key or token, and no
  role or permission that signs or makes tokens or keys. The wrapper fails if a file
  names one.
- Terms that look like planning IDs but are real (a machine type, say) go in
  `scripts/check-references.allow`.
- No lock file is committed: Terraform and OpenTofu record different registry hosts.

## Versions

The module's MAJOR.MINOR follows the Knoggin version it installs; its PATCH is the
module's own. Tags are `vMAJOR.MINOR.PATCH`.

release-please keeps a release pull request open with `CHANGELOG.md` and the next
version; merging it tags the release. A release moves PATCH only, whatever the commit
types. To move to a new Knoggin release, run the `knoggin-bump` workflow with its
version. It reads the image digest from GHCR, verifies the image's build attestation and
the signature of the chart version made for it, and opens a pull request that sets the
`image` and `chart_version` defaults, the digest in the tests, the chart tag
`scripts/check-render.sh` pins and the README's version table (`scripts/bump.sh` makes
the edits; `scripts/test-bump.sh tofu` tests them, then runs the module's tests on the
edited copy). When the Knoggin MAJOR.MINOR is new, that pull request carries a
`Release-As` footer, so the next release is `vMAJOR.MINOR.0`.
