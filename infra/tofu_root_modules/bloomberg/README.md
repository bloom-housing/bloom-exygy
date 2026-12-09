# Bloom jurisdictions

One directory per client (jurisdiction). Each is its own OpenTofu root module with its own state
file, `s3://bloom-core-tofu-state-files/bloomberg/<jurisdiction_name>/terraform.tfstate`, so a plan
or apply in one directory can never change another client.

```
bloomberg/
  bloomberg_dev_east/
    jurisdiction-spec.yaml   # everything specific to this client
    versions.tf              # this client's state file key
    main.tf                  # identical in every client directory
    variables.tf             # identical in every client directory
    .terraform.lock.hcl
```

All the deployment logic is in
`tofu_importable_modules/bloomberg_deployment/stacks/jurisdiction_spec_sheet`. Account-wide and
per-region resources (the shared VPC, shared SES identities, Prometheus and Grafana) are in
`../bloomberg_shared`.

## Deploying a client

```bash
cd bloomberg_dev_east
tofu init
tofu plan
```

In CI, run the same commands in each client directory, one at a time, with `TF_VAR_aws_profile=""`
so the OIDC credentials are used. The order is:

1. `../bloomberg_shared`: the network the clients run in, shared SES identities, Prometheus, and
   Grafana with its dashboards. Apply it again whenever a client is added.
2. Each client directory.

`bloomberg_shared` only manages Grafana's dashboards while `grafana_content_enabled` is true in
its `shared_settings.yaml`. It must be false for the apply that first creates the Grafana
workspace, or replaces it (e.g. a new `observability_region`): set it true and apply again
afterwards.

## Adding a client

1. Copy an existing client directory, e.g. to `bloomberg_<name>/`.
2. In `jurisdiction-spec.yaml`, set `jurisdiction_name` and the rest of the settings. The name must
   be unique, and so must `domain_name`. Set `bloom_public_site.env_vars.JURISDICTION_NAME` to the
   jurisdiction's name in the database (the plan fails without it; the public site can't start).
3. In `versions.tf`, set `tofu_state_key` to `bloomberg/<jurisdiction_name>/terraform.tfstate`.
   The plan fails if it doesn't match `jurisdiction_name`, so a copied directory can't plan
   against the original client's state.
4. Apply `../bloomberg_shared` (the client's dashboards, and its network if the region is new),
   then this directory.

The jurisdiction name is at most 17 characters, so the load balancer and target group names fit
within AWS's 32-character limit.

The first apply requests the TLS certificate; see `certificate_validated` in the spec sheet.

Every client's plan reads the other clients' spec sheets, only to check that jurisdiction names,
host names and SES identities are unique across the account.
