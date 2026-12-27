output "frontend_delivery_pipeline" {
  value       = google_clouddeploy_delivery_pipeline.frontend_pipeline.name
  description = "Cloud Deploy delivery pipeline name for the frontend"
}

output "backend_delivery_pipeline" {
  value       = google_clouddeploy_delivery_pipeline.backend_pipeline.name
  description = "Cloud Deploy delivery pipeline name for the backend"
}

output "dev_target" {
  value       = google_clouddeploy_target.dev.name
  description = "Cloud Deploy dev Cloud Run target"
}

output "prod_target" {
  value       = google_clouddeploy_target.production.name
  description = "Cloud Deploy prod Cloud Run target (manual approval required)"
}

output "function_delivery_pipeline" {
  value       = google_clouddeploy_delivery_pipeline.function_pipeline.name
  description = "Cloud Deploy delivery pipeline name for the Cloud Run function"
}

output "dev_function_target" {
  value       = google_clouddeploy_target.dev_function.name
  description = "Cloud Deploy dev Cloud Run function target"
}

output "prod_function_target" {
  value       = google_clouddeploy_target.prod_function.name
  description = "Cloud Deploy prod Cloud Run function target (manual approval required)"
}

# output "binauthz_attestor_name" {
#   value       = module.carshub_binary_auth.attestor_name
#   description = "Binary Authorization attestor name used by Cloud Build"
# }
#
# output "binauthz_kms_key_version" {
#   value       = module.carshub_binary_auth.kms_key_version_id
#   description = "KMS CryptoKeyVersion resource path used for signing Binary Authorization attestations"
# }
