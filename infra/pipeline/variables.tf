variable "location" {
  type        = string
  description = "Default GCP region for Cloud Build triggers and Cloud Deploy pipeline resources"
}

variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "environment" {
  type        = string
  default     = "dev"
  description = "Environment name for Cloud Build triggers and Cloud Build service account"
}

variable "dev_location" {
  type        = string
  default     = ""
  description = "GCP region for the dev Cloud Run target (defaults to var.location)"
}

variable "prod_location" {
  type        = string
  default     = ""
  description = "GCP region for the production Cloud Run target (defaults to var.location)"
}

variable "cloud_run_sa_email" {
  type        = string
  default     = ""
  description = "Cloud Run runtime SA email (defaults to carshub-cloud-run-sa-<environment>@<project_id>.iam.gserviceaccount.com)"
}

variable "backend_lb_ip" {
  type        = string
  default     = ""
  description = "Optional dev backend load balancer IP (also used for smoke tests)"
}

variable "prod_backend_lb_ip" {
  type        = string
  default     = ""
  description = "Optional prod backend load balancer IP for frontend BASE_URL"
}

variable "cdn_lb_ip" {
  type        = string
  default     = ""
  description = "Optional dev CDN load balancer IP"
}

variable "prod_cdn_lb_ip" {
  type        = string
  default     = ""
  description = "Optional prod CDN load balancer IP"
}

variable "frontend_lb_ip" {
  type        = string
  default     = ""
  description = "Optional dev frontend load balancer IP for smoke tests"
}

variable "dev_db_ip" {
  type        = string
  default     = ""
  description = "Optional dev Cloud SQL private IP override (auto-read from existing Cloud Run service if empty)"
}

variable "prod_db_ip" {
  type        = string
  default     = ""
  description = "Optional prod Cloud SQL private IP override (auto-read from existing Cloud Run service if empty)"
}

variable "enable_prod_verify" {
  type        = bool
  default     = false
  description = "Enable post-deploy Skaffold verification on the prod stage"
}

variable "function_source_bucket" {
  type        = string
  default     = ""
  description = "GCS bucket for immutable Cloud Run function source zips (defaults to carshub-media-code-<environment>)"
}

variable "function_dev_sa_email" {
  type        = string
  default     = ""
  description = "Runtime SA email for dev Cloud Run function (defaults to carshub-function-app-sa-dev@<project_id>.iam.gserviceaccount.com)"
}

variable "function_prod_sa_email" {
  type        = string
  default     = ""
  description = "Runtime SA email for prod Cloud Run function (defaults to carshub-function-app-sa-prod@<project_id>.iam.gserviceaccount.com)"
}

# variable "binauthz_kms_location" {
#   type        = string
#   default     = "global"
#   description = "GCP location for the Binary Authorization Cloud KMS key ring"
# }
#
# variable "manage_binauthz_policy" {
#   type        = bool
#   default     = true
#   description = "Whether infra/pipeline manages the project-level Binary Authorization policy"
# }
#
# variable "binauthz_enforcement_mode" {
#   type        = string
#   default     = "ENFORCED_BLOCK_AND_AUDIT_LOG"
#   description = "Binary Authorization enforcement mode (ENFORCED_BLOCK_AND_AUDIT_LOG or DRYRUN_AUDIT_LOG_ONLY)"
# }
