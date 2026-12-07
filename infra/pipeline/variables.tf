variable "location" {
  type        = string
  description = "Default GCP region for pipeline resources"
}

variable "project_id" {
  type        = string
  description = "GCP Project ID"
}

variable "environment" {
  type        = string
  default     = "dev"
  description = "Environment name for Cloud Build triggers and service account"
}

variable "dev_location" {
  type        = string
  default     = ""
  description = "GCP region for the dev Cloud Run target (defaults to var.location)"
}

variable "staging_location" {
  type        = string
  default     = ""
  description = "GCP region for the staging Cloud Run target (defaults to var.location)"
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
  description = "Optional backend load balancer IP"
}

variable "cdn_lb_ip" {
  type        = string
  default     = ""
  description = "Optional CDN load balancer IP"
}

variable "frontend_lb_ip" {
  type        = string
  default     = ""
  description = "Optional frontend load balancer IP"
}