resource "aws_secretsmanager_secret" "mapbox_api_key" {
  region      = var.aws_region
  name_prefix = "${var.name_prefix}-mapbox-api-key-"
  description = "API key for Mapbox. Value must be manually set via the AWS console."
}

resource "aws_secretsmanager_secret" "google_translate_api_key" {
  region      = var.aws_region
  name_prefix = "${var.name_prefix}-google-translate-api-key-"
  description = "API key for Google Translate. Value must be manually set via the AWS console."
}

# Create a secret key used by the API to sign JWTs.
ephemeral "random_password" "api_jwt_signing_key" {
  length  = 256
  special = false # alphanumeric only, so the value is safe in env vars or configs
}

resource "aws_secretsmanager_secret_version" "api_jwt_signing_key" {
  region    = var.aws_region
  secret_id = aws_secretsmanager_secret.api_jwt_signing_key.id

  secret_string_wo         = ephemeral.random_password.api_jwt_signing_key.result
  secret_string_wo_version = 1 # bump to rotate key
}

# Create a secret key used by the API to sign JWTs.
ephemeral "random_password" "public_site_revalidate_secret" {
  length  = 256
  special = false # alphanumeric only, so the value is safe in env vars or configs
}

resource "aws_secretsmanager_secret_version" "public_site_revalidate_secret" {
  region    = var.aws_region
  secret_id = aws_secretsmanager_secret.public_site_revalidate_secret.id

  secret_string_wo         = ephemeral.random_password.public_site_revalidate_secret.result
  secret_string_wo_version = 1 # bump to rotate key
}

resource "aws_secretsmanager_secret" "public_site_revalidate_secret" {
  region                  = var.aws_region
  description             = "Secret authenticating the API's rebuild requests to the public site, and the site's reads for those rebuilds"
  name_prefix             = "bloom-public-site-revalidate-secret" # avoids 'you can't create this secret because a secret with this name is already scheduled for deletion' issue when re-deploying an account.
  recovery_window_in_days = 7                                     # minimum
}

resource "aws_secretsmanager_secret" "api_jwt_signing_key" {
  region                  = var.aws_region
  description             = "Key used by the Bloom API to sign JWTs"
  name_prefix             = "${var.name_prefix}-api-jwt-signing-key" # avoids 'you can't create this secret because a secret with this name is already scheduled for deletion' issue when re-deploying an account.
  recovery_window_in_days = 7                                        # minimum
}

# Password for the first partners-site admin, which dbseed creates (DBSEED_ADMIN_EMAIL). Like the
# JWT key, the value is ephemeral and write-only, so it's never stored in tofu state; read it from
# Secrets Manager. It meets Bloom's password rules (api/src/utilities/password-regex.ts).
ephemeral "random_password" "admin_password" {
  count            = var.create_admin_password ? 1 : 0
  length           = 24
  min_upper        = 1
  min_lower        = 1
  min_numeric      = 1
  min_special      = 1
  override_special = "#?!@$%^&*-"
}

resource "aws_secretsmanager_secret" "admin_password" {
  count                   = var.create_admin_password ? 1 : 0
  region                  = var.aws_region
  description             = "Initial password of the Bloom partners admin that dbseed creates. Only used when the admin is first created; changing it later does not change their password."
  name_prefix             = "${var.name_prefix}-admin-password-"
  recovery_window_in_days = 7
}

resource "aws_secretsmanager_secret_version" "admin_password" {
  count     = var.create_admin_password ? 1 : 0
  region    = var.aws_region
  secret_id = aws_secretsmanager_secret.admin_password[0].id

  secret_string_wo         = ephemeral.random_password.admin_password[0].result
  secret_string_wo_version = 1
}
