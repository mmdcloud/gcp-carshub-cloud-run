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
