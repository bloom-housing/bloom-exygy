output "api_key_secret_arns" {
  value = {
    mapbox_api_key                = aws_secretsmanager_secret.mapbox_api_key.arn
    google_translate_api_key      = aws_secretsmanager_secret.google_translate_api_key.arn
    api_jwt_signing_key           = aws_secretsmanager_secret.api_jwt_signing_key.arn
    public_site_revalidate_secret = aws_secretsmanager_secret.public_site_revalidate_secret.arn
  }
  description = "ARNs of the API key secrets in Secrets Manager."
}

output "admin_password_secret_arn" {
  value       = one(aws_secretsmanager_secret.admin_password[*].arn)
  description = "ARN of the dbseed admin password secret, or null if there isn't one."
}
