# bloom_prodlike

Production-like staging/QA environment. It runs the same stack as the bloomberg jurisdictions,
`tofu_importable_modules/bloomberg_deployment/stacks/jurisdiction`, in the `bloom_prod` AWS account.
Its state is at `bloom-prodlike/state` in the bucket the bloomberg state files are in.

Unlike a bloomberg jurisdiction, it creates its own VPC, Prometheus and Grafana (there is no
`bloomberg_shared` in this account), and its configuration is in `main.tf`, not in S3.

## First deployment

1. The VPC needs an Elastic IP for its NAT gateway. The default quota is 5 per region.
2. Give the deployer access; see [Deployer permissions](#deployer-permissions). It can't write this
   state file or manage `bloom-prodlike-*` resources until then.
3. Set `DBSEED_ADMIN_EMAIL` in `main.tf` to get a partners site admin.
4. Create the secrets, then set the values of `bloom-prodlike-google-translate-api-key-*` and
   `bloom-prodlike-mapbox-api-key-*` in Secrets Manager. ECS can't start the API or the sites while
   theirs has no value, and the next step waits for the API to start.

   ```bash
   tofu init
   tofu apply -var git_sha=<sha> -target=module.bloom.module.secretsmanager
   ```

   This also creates the ECS service-linked role. If that fails because the name is already taken,
   the account still has the role: import it, then apply again.

   ```bash
   tofu import -var git_sha=<sha> aws_iam_service_linked_role.ecs arn:aws:iam::966936071156:role/aws-service-role/ecs.amazonaws.com/AWSServiceRoleForECS
   ```

5. Apply everything, with both `certificate_validated` and `grafana_content_enabled` false:

   ```bash
   tofu apply -var git_sha=<sha>
   ```

   The release's dbseed image must support the `DBSEED_*` settings (`api/prisma/seed-config.ts` in
   Bloom). An older one seeds sample data instead, without the jurisdiction the public site needs.
6. Add the DKIM records under `ses` in the `dns_records` output to the `exygy.dev` DNS. The API can't
   send email until AWS has verified them.
7. Once the `certificate_status` output is `ISSUED`, set both to true and apply again. While
   `domain_name` is the same as `bloom_prod`'s, its existing DNS record also validates this
   certificate.
8. Point the CNAMEs of `domain_name` and `partners.<domain_name>` at the new load balancer (also in
   `dns_records`).

For an infrastructure-only change, keep the deployed release:

```bash
tofu apply -var git_sha="$(tofu output -raw deployed_git_sha)"
```

## Deployer permissions

`../bloom_prodlike_deployer_permission_set_policy` manages what the `bloom-prod-deployer` permission
set and the `bloom-terraform-cicd-actions` role can do. It takes both over from
`../bloom_prod_deployer_permission_set_policy`, which must not be applied again: it would put the old
permissions back.

1. The state bucket is in another AWS account, so its bucket policy must allow these too. As an admin
   of that account, add:

   - `bloom-prodlike/state` and `bloom-prodlike/state.tflock` to the `Resource` list of the
     `ProdStateFiles` statement.
   - `bloom-prodlike-deployer-permissionset-policy/state` and
     `bloom-prodlike-deployer-permissionset-policy/state.tflock` to the `Resource` list of the
     `ProdDeployerPermissionSetStateFiles` statement.

2. Apply it. The first plan must import 20 resources and destroy none:

   ```bash
   cd ../bloom_prodlike_deployer_permission_set_policy
   tofu init
   tofu apply
   ```

3. Make the old root forget the resources, without deleting them. Then its directory can be deleted.

   ```bash
   cd ../bloom_prod_deployer_permission_set_policy
   tofu init
   tofu state rm module.deployer_permission_set
   ```

## Replacing bloom_prod

`bloom_prod`'s infrastructure was destroyed on 2026-12-22; only its certificate is left in its state.

- **Data**: nothing is copied from `bloom_prod`. Its last database is in the RDS snapshot
  `bloom-db-finalsnapshot`.
- **Audit log**: `bloom_prod` created the account's CloudTrail event data store. This environment
  doesn't create one.
- **CI**: `aws_prod_deployent.yml` and `aws_prod_image_deploy.yml` still deploy `bloom_prod`; point
  their `WORKING_DIR` here.
