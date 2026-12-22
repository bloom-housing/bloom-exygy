# Bloom jurisdictions

Every jurisdiction (client) is deployed by the one root module in `jurisdiction/`, into its own
state file, `bloomberg/<jurisdiction_name>/terraform.tfstate` in the state bucket. A run deploys
exactly one jurisdiction, chosen by `-var jurisdiction_name=...`; the same variable picks both its
configuration and its state file, so a plan or apply for one client can never change another.

This repository holds no client configuration. It lives in the state bucket, under its own prefix:

```
s3://<tofu_state_bucket>/
  bloomberg/<jurisdiction_name>/terraform.tfstate              # state: written by the deployer
  bloomberg/_shared/state                                      # bloomberg_shared's state
  bloomberg-config/<jurisdiction_name>/jurisdiction-spec.yaml  # configuration: read-only to the deployer
  bloomberg-config/_shared/shared_settings.yaml
```

The format of both files is documented in `jurisdiction-spec.example.yaml` and
`../bloomberg_shared/shared_settings.example.yaml`. The AWS account number and the bucket name are
kept out of the repository too: copy `env.example.sh` to `env.sh` (gitignored), fill it in, and
`source` it first. In CI, set `TF_VAR_aws_account_number` and `TF_VAR_tofu_state_bucket` as
secrets.

All the deployment logic is in
`tofu_importable_modules/bloomberg_deployment/stacks/jurisdiction_spec_sheet`; the configuration is
read by `.../modules/spec_sheet_store`. Account-wide and per-region resources (the shared VPC,
shared SES identities, Prometheus and Grafana) are in `../bloomberg_shared`.

## Editing configuration

Use `infra/scripts/bloomberg-config.sh`, which works in `infra/.bloomberg-config/` (gitignored):

```bash
source tofu_root_modules/bloomberg/env.sh
scripts/bloomberg-config.sh list
scripts/bloomberg-config.sh pull <jurisdiction_name>   # or _shared
# edit infra/.bloomberg-config/<jurisdiction_name>/jurisdiction-spec.yaml
scripts/bloomberg-config.sh diff <jurisdiction_name>
scripts/bloomberg-config.sh push <jurisdiction_name>
```

`push` checks the YAML and that `jurisdiction_name` matches its directory, and uploads it as
`text/yaml`; tofu can't read a file uploaded as binary. It needs credentials that may write
`bloomberg-config/` (`AWS_PROFILE` or `BLOOMBERG_CONFIG_PROFILE`); the deployer can only read it.
The bucket is versioned, so earlier versions of a file can be restored from S3.

## Deploying a jurisdiction

```bash
source env.sh
cd jurisdiction
tofu init -reconfigure -var jurisdiction_name=<jurisdiction_name>
tofu plan -var jurisdiction_name=<jurisdiction_name>
```

`-reconfigure` is needed whenever you switch jurisdictions, since each has its own state file.

In CI, run the same commands once per jurisdiction, one at a time (e.g. a matrix built from
`bloomberg-config.sh list`), with `TF_VAR_aws_profile=""` so the OIDC credentials are used. If the
CI logs are public, don't print the full plan or post it on pull requests: it shows the client's
configuration. The order is:

1. `../bloomberg_shared`: the network the clients run in, shared SES identities, Prometheus, and
   Grafana with its dashboards. Apply it again whenever a jurisdiction is added.
2. Each jurisdiction.

`bloomberg_shared` only manages Grafana's dashboards while `grafana_content_enabled` is true in
the shared settings. It must be false for the apply that first creates the Grafana workspace, or
replaces it (e.g. a new `observability_region`): set it true and apply again afterwards.

## Releasing a new version of Bloom

`base_deployment_image` in the shared settings pins the release (a Bloom git sha) every jurisdiction
runs. To upgrade, change it, `scripts/bloomberg-config.sh push _shared`, and apply each jurisdiction;
until its next apply, a jurisdiction stays on the release it has. `bloomberg_shared` itself doesn't
need an apply.

The most specific setting wins:

1. `bloom_services_config.<service>.image_override` in a spec sheet: one service's full image.
2. `base_deployment_image` in a spec sheet: every Bloom service in that jurisdiction, e.g. to try a
   release in one jurisdiction first, or hold one back. Remove it to follow the shared release again.
3. `base_deployment_image` in the shared settings.

The metrics collector isn't part of a Bloom release, so this doesn't change its image.

## Adding a jurisdiction

1. Copy `jurisdiction-spec.example.yaml` to
   `infra/.bloomberg-config/<jurisdiction_name>/jurisdiction-spec.yaml` and fill it in. The name
   must be unique, and so must `domain_name`. Set `bloom_public_site.env_vars.JURISDICTION_NAME` to
   the jurisdiction's name in the database (the plan fails without it; the public site can't
   start).
2. `scripts/bloomberg-config.sh push <jurisdiction_name>`.
3. Apply `../bloomberg_shared` (the jurisdiction's dashboards, and its network if the region is
   new), then `jurisdiction/` with `-var jurisdiction_name=<jurisdiction_name>`.

The jurisdiction name is at most 17 characters, so the load balancer and target group names fit
within AWS's 32-character limit.

The first apply requests the TLS certificate; see `certificate_validated` in the spec sheet.

Every jurisdiction's plan reads the other jurisdictions' spec sheets, only to check that host names
and SES identities are unique across the account.
