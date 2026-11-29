<!-- SPDX-License-Identifier: Apache-2.0 -->
# Knoggin on Google Cloud

A Terraform and OpenTofu module that runs [Knoggin](https://github.com/knoggin-memory/knoggin),
a memory server for AI agents, on Google Cloud, and installs the
[Knoggin chart](https://github.com/knoggin-memory/helm-charts) with values for it.

## What it makes

One Knoggin server, in one region, in one Google Cloud project used for nothing else:

- its own VPC with private nodes, Private Google Access and one Cloud NAT;
- a GKE Autopilot cluster;
- Cloud SQL for PostgreSQL on a private address, reached through the Cloud SQL Auth
  Proxy with IAM database login, so no database password exists;
- one Cloud Storage bucket for encrypted snapshots;
- one Cloud KMS key ring with the master key and a second key that encrypts Kubernetes
  Secrets in the cluster;
- three Google service accounts (router, lifecycle job, nodes) and Workload Identity
  bindings for the router's and the lifecycle job's Kubernetes service accounts;
- a global address, a Google-managed certificate, an SSL policy, and optionally the DNS
  records;
- the submodule `modules/release`, which installs the chart.

User pods get no Google identity, run under gVisor, and can reach only the router pods
on port 8443. Snapshots go through the routers, so a user pod cannot upload to a bucket.

The module makes no secret: no HMAC key, no service account key, no database password.
You make the few secrets Knoggin needs and keep them in two Kubernetes Secrets.

| Module | Knoggin | Image digest | Chart |
| --- | --- | --- | --- |
| 0.1.0 | 0.1.0 | not released yet | not released yet |

The module's MAJOR.MINOR follows the Knoggin version it installs; its PATCH is the
module's own.

## Read before you apply

- **Use a project for nothing else.** Project-level roles reach the master key, and
  Workload Identity treats the same Kubernetes namespace and service account name in any
  cluster of the project as the same identity.
- **Operators can read memories.** Anyone who can set IAM on the project or on the master
  key, or create pods in the release namespace, can act as the router. Give those rights
  only to the people who run Knoggin.
- **Never disable or destroy a master key version.** Every snapshot it wrapped becomes
  unreadable. The module refuses to destroy the key; Cloud KMS rotates it on its own.
- **User nodes.** By default user pods may share nodes with the routers; gVisor is the
  wall between them, and each user pod requests the least CPU Autopilot allows for its
  memory (231 millicores for 1536 MiB). `user_node_separation = true` gives user pods
  nodes of their own, so no router shares a node with user code; Autopilot then bills
  at least half a CPU per user pod.
- **Sign-in.** Name who may use Knoggin in `allowed_email_domains` or `allowed_emails`,
  or set `open_sign_up = true` to give everyone your sign-in provider admits an account
  and a container. The plan fails with neither or both.

## Usage

[`examples/complete`](examples/complete) is a whole deployment:

```hcl
module "knoggin" {
  source = "knoggin-memory/knoggin/google"

  project_id            = "my-knoggin-project"
  region                = "europe-west1"
  hostname              = "memory.example.com"
  auth_issuer           = "https://auth.example.com"
  auth_web_client_id    = "knoggin-web"
  image                 = "ghcr.io/knoggin-memory/knoggin@sha256:<digest>"
  admin_subjects        = ["<your sign-in subject>"]
  allowed_email_domains = ["example.com"]
}

data "google_client_config" "this" {}

provider "helm" {
  kubernetes = {
    host  = "https://${module.knoggin.control_plane_dns}"
    token = data.google_client_config.this.access_token
  }
}

module "release" {
  source = "knoggin-memory/knoggin/google//modules/release"

  values        = module.knoggin.chart_values
  chart_version = "<chart version>"
}
```

The cluster's control plane is reached by its DNS endpoint, authorized by IAM: the
Helm provider needs no bastion and no address allow list. If you change `release_name`
or `namespace`, give the release submodule the same ones.

Any other chart value goes in the release submodule's `extra_values`, which Helm merges
over `values`. It can override anything. Changing `users.*` there weakens how user pods
are fenced off.

## First install

Run these from the folder of your configuration. `<region>` is your region and `<image>`
the image you gave the module; the other names in angle brackets are the module's
outputs, which the example passes on as its own.

1. Build everything except the release:

   ```sh
   terraform apply -target=module.knoggin    # or: tofu apply -target=module.knoggin
   ```

2. Reach the cluster:

   ```sh
   gcloud container clusters get-credentials <cluster_name> --location <region> --dns-endpoint
   ```

3. Make the secret files in a new folder only you can read. The image makes the keys
   (run it on a machine with Docker):

   ```sh
   umask 077
   mkdir -p secrets/router secrets/lifecycle
   docker run --rm --user "$(id -u):$(id -g)" -v "$PWD/secrets/router:/out" <image> key generate --out /out/state_key
   docker run --rm --user "$(id -u):$(id -g)" -v "$PWD/secrets/router:/out" <image> admin internal-cert --out-dir /out
   openssl rand -base64 32 > secrets/router/internal_secret
   cp secrets/router/state_key secrets/lifecycle/state_key
   ```

   Write the web UI's client secret from your sign-in provider into
   `secrets/router/web_client_secret`. Each workload's database address comes from the
   `postgres_urls` output; it holds no password:

   ```sh
   terraform output -json postgres_urls | jq -j .router > secrets/router/postgres_url
   terraform output -json postgres_urls | jq -j .lifecycle > secrets/lifecycle/postgres_url
   ```

   Each workload reaches the bucket with an HMAC key of its own service account,
   `<router_service_account>` and `<lifecycle_service_account>`:

   ```sh
   gcloud storage hmac create <router_service_account> --format='value(metadata.accessId,secret)' |
     { read -r id secret; printf '[default]\naws_access_key_id = %s\naws_secret_access_key = %s\n' "$id" "$secret" > secrets/router/s3_credentials; }
   gcloud storage hmac create <lifecycle_service_account> --format='value(metadata.accessId,secret)' |
     { read -r id secret; printf '[default]\naws_access_key_id = %s\naws_secret_access_key = %s\n' "$id" "$secret" > secrets/lifecycle/s3_credentials; }
   chmod 600 secrets/*/*
   ```

   The router's folder now holds seven files, the lifecycle job's three.

4. Store them as the two Secrets:

   ```sh
   kubectl create namespace knoggin
   kubectl -n knoggin create secret generic knoggin-router --from-file=secrets/router/
   kubectl -n knoggin create secret generic knoggin-lifecycle --from-file=secrets/lifecycle/
   ```

5. Delete the files: `rm -r secrets`.

6. If `dns_zone` is not set, create the two records the `dns_records` output lists at
   your DNS host: the address, and the certificate's authorization.

7. Install the chart:

   ```sh
   terraform apply
   ```

8. Check the deployment:

   ```sh
   helm test knoggin -n knoggin
   kubectl -n knoggin exec deploy/knoggin-router -- knoggin admin selftest
   ```

## Rotating an HMAC key

For the router (the lifecycle job is the same with its own account and Secret; its next
run reads the new key):

```sh
umask 077
gcloud storage hmac create <router_service_account> --format='value(metadata.accessId,secret)' |
  { read -r id secret; printf '{"stringData":{"s3_credentials":"[default]\\naws_access_key_id = %s\\naws_secret_access_key = %s\\n"}}' "$id" "$secret" > patch.json; }
kubectl -n knoggin patch secret knoggin-router --patch-file patch.json
rm patch.json
kubectl -n knoggin rollout restart deploy/knoggin-router
kubectl -n knoggin rollout status deploy/knoggin-router
gcloud storage hmac list --service-account <router_service_account>
gcloud storage hmac update <old access id> --deactivate
gcloud storage hmac delete <old access id>
```

## Upgrading

Move to the module version that goes with the Knoggin version you want, and run
`terraform apply`.

## Removing a deployment

1. Set `deletion_protection = false` and apply.
2. Run `terraform destroy`. The two keys refuse to be destroyed, on purpose: remove them
   from the state and destroy again. They stay in Cloud KMS.

   ```sh
   terraform state rm module.knoggin.google_kms_crypto_key.master module.knoggin.google_kms_crypto_key.gke_secrets
   ```

3. The bucket must be emptied by hand before it can go.
4. The two database users and the service networking connection are left behind.
5. A custom role ID cannot be used again for some weeks: to rebuild at once, pick a new
   `name`.

## Verifying the image and the chart

The image is signed by the Knoggin repository, and the chart by the chart repository:

```sh
cosign verify ghcr.io/knoggin-memory/knoggin@sha256:<digest> \
  --certificate-identity https://github.com/knoggin-memory/knoggin/.github/workflows/release.yml@refs/heads/main \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com
cosign verify \
  --certificate-identity "https://github.com/knoggin-memory/helm-charts/.github/workflows/release.yml@refs/tags/knoggin-<version>" \
  --certificate-oidc-issuer https://token.actions.githubusercontent.com \
  ghcr.io/knoggin-memory/charts/knoggin:<version>
```

Licensed under the Apache License 2.0 ([`LICENSE`](LICENSE)). Report security issues as
[`SECURITY.md`](SECURITY.md) describes. Contributions: [`CONTRIBUTING.md`](CONTRIBUTING.md).
