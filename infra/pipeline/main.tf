locals {
  dev_location       = coalesce(var.dev_location, var.location)
  prod_location      = coalesce(var.prod_location, var.location)
  cloud_run_sa_email = coalesce(var.cloud_run_sa_email, "carshub-cloud-run-sa-${var.environment}@${var.project_id}.iam.gserviceaccount.com")
}

module "carshub_cloudbuild_service_account" {
  source        = "../modules/service-account"
  account_id    = "carshub-cloudbuild-sa-${var.environment}"
  display_name  = "CarsHub Cloudbuild Service Account"
  project_id    = var.project_id
  member_prefix = "serviceAccount"
  permissions = [
    "roles/cloudbuild.builds.builder",
    "roles/run.developer",
    "roles/logging.logWriter",
    "roles/artifactregistry.writer",
    "roles/clouddeploy.releaser",
    "roles/storage.objectAdmin"
  ]
}

# Cloud Build may act as the Cloud Run SA and the Cloud Deploy execution SA
resource "google_service_account_iam_member" "cloudbuild_act_as_run_sa" {
  service_account_id = "projects/${var.project_id}/serviceAccounts/${local.cloud_run_sa_email}"
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.carshub_cloudbuild_service_account.sa_email}"
}

resource "google_service_account_iam_member" "cloudbuild_act_as_clouddeploy_runner" {
  service_account_id = google_service_account.clouddeploy_runner.name
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.carshub_cloudbuild_service_account.sa_email}"
}

module "carshub_cloudbuild_frontend_trigger" {
  source         = "../modules/cloudbuild"
  trigger_name   = "carshub-frontend-trigger-${var.environment}"
  location       = var.location
  repo_name      = "mmdcloud-gcp-carshub-cloud-run"
  source_uri     = "https://github.com/mmdcloud/gcp-carshub-cloud-run"
  source_ref     = "^master$"
  repo_type      = "GITHUB"
  filename       = "src/frontend/cloudbuild.yaml"
  included_files = ["src/frontend/**"]
  substitutions = {
    _PROJECT_ID         = var.project_id
    _ENVIRONMENT        = var.environment
    _REGION             = local.dev_location
    _PIPELINE_REGION    = var.location
    _DEV_REGION         = local.dev_location
    _PROD_REGION        = local.prod_location
    _DELIVERY_PIPELINE  = google_clouddeploy_delivery_pipeline.frontend_pipeline.name
    _APP_DIR            = "src/frontend"
    _BACKEND_IP_ADDRESS = var.backend_lb_ip
    _PROD_BACKEND_IP    = var.prod_backend_lb_ip
    _CDN_IP_ADDRESS     = var.cdn_lb_ip
    _PROD_CDN_IP        = var.prod_cdn_lb_ip
    _SMOKE_TEST_URL     = var.frontend_lb_ip != "" ? "http://${var.frontend_lb_ip}/auth/signin" : ""
  }
  service_account = module.carshub_cloudbuild_service_account.id
}

module "carshub_cloudbuild_backend_trigger" {
  source         = "../modules/cloudbuild"
  trigger_name   = "carshub-backend-trigger-${var.environment}"
  location       = var.location
  repo_name      = "mmdcloud-gcp-carshub-cloud-run"
  source_uri     = "https://github.com/mmdcloud/gcp-carshub-cloud-run"
  source_ref     = "^master$"
  repo_type      = "GITHUB"
  filename       = "src/backend/api/cloudbuild.yml"
  included_files = ["src/backend/api/**"]
  substitutions = {
    _PROJECT_ID        = var.project_id
    _ENVIRONMENT       = var.environment
    _REGION            = local.dev_location
    _PIPELINE_REGION   = var.location
    _DEV_REGION        = local.dev_location
    _PROD_REGION       = local.prod_location
    _DELIVERY_PIPELINE = google_clouddeploy_delivery_pipeline.backend_pipeline.name
    _APP_DIR           = "src/backend/api"
    _DEV_DB_IP         = var.dev_db_ip
    _PROD_DB_IP        = var.prod_db_ip
    _SMOKE_TEST_URL    = var.backend_lb_ip != "" ? "http://${var.backend_lb_ip}/" : ""
  }
  service_account = module.carshub_cloudbuild_service_account.id
}

resource "google_project_service" "clouddeploy" {
  project            = var.project_id
  service            = "clouddeploy.googleapis.com"
  disable_on_destroy = false
}

resource "google_service_account" "clouddeploy_runner" {
  project      = var.project_id
  account_id   = "clouddeploy-exec-sa"
  display_name = "Cloud Deploy Execution Service Account"
}

# Required role for Cloud Deploy execution environments
resource "google_project_iam_member" "clouddeploy_job_runner" {
  project = var.project_id
  role    = "roles/clouddeploy.jobRunner"
  member  = "serviceAccount:${google_service_account.clouddeploy_runner.email}"
}

# Required for deploying to Cloud Run services
resource "google_project_iam_member" "clouddeploy_run_developer" {
  project = var.project_id
  role    = "roles/run.developer"
  member  = "serviceAccount:${google_service_account.clouddeploy_runner.email}"
}

resource "google_project_iam_member" "clouddeploy_sa_user" {
  project = var.project_id
  role    = "roles/iam.serviceAccountUser"
  member  = "serviceAccount:${google_service_account.clouddeploy_runner.email}"
}

# Required for custom Cloud Deploy execution SA to write render/deploy logs and artifacts
resource "google_project_iam_member" "clouddeploy_log_writer" {
  project = var.project_id
  role    = "roles/logging.logWriter"
  member  = "serviceAccount:${google_service_account.clouddeploy_runner.email}"
}

resource "google_project_iam_member" "clouddeploy_storage_admin" {
  project = var.project_id
  role    = "roles/storage.objectAdmin"
  member  = "serviceAccount:${google_service_account.clouddeploy_runner.email}"
}

# Dev Target
resource "google_clouddeploy_target" "dev" {
  project          = var.project_id
  location         = var.location
  name             = "dev-run"
  description      = "Dev Cloud Run target"
  require_approval = false

  run {
    location = "projects/${var.project_id}/locations/${local.dev_location}"
  }

  execution_configs {
    usages          = ["RENDER", "DEPLOY"]
    service_account = google_service_account.clouddeploy_runner.email
  }

  depends_on = [google_project_service.clouddeploy]
}

# Production Target (enforces manual approval gate before promotion)
resource "google_clouddeploy_target" "production" {
  project          = var.project_id
  location         = var.location
  name             = "prod-run"
  description      = "Production Cloud Run target"
  require_approval = true

  run {
    location = "projects/${var.project_id}/locations/${local.prod_location}"
  }

  execution_configs {
    usages          = var.enable_prod_verify ? ["RENDER", "DEPLOY", "VERIFY"] : ["RENDER", "DEPLOY"]
    service_account = google_service_account.clouddeploy_runner.email
  }

  depends_on = [google_project_service.clouddeploy]
}

# Frontend Delivery Pipeline: dev -> prod (with approval)
resource "google_clouddeploy_delivery_pipeline" "frontend_pipeline" {
  project         = var.project_id
  location        = var.location
  name            = "frontend-delivery-pipeline"
  description     = "Frontend dev to production promotion pipeline"
  deletion_policy = "DELETE"

  serial_pipeline {
    stages {
      target_id = google_clouddeploy_target.dev.name
      profiles  = ["dev"]
    }

    stages {
      target_id = google_clouddeploy_target.production.name
      profiles  = ["prod"]
      strategy {
        standard {
          verify = var.enable_prod_verify
        }
      }
    }
  }

  depends_on = [google_project_service.clouddeploy]
}

# Backend Delivery Pipeline: dev -> prod (with approval)
resource "google_clouddeploy_delivery_pipeline" "backend_pipeline" {
  project         = var.project_id
  location        = var.location
  name            = "backend-delivery-pipeline"
  description     = "Backend dev to production promotion pipeline"
  deletion_policy = "DELETE"

  serial_pipeline {
    stages {
      target_id = google_clouddeploy_target.dev.name
      profiles  = ["dev"]
    }

    stages {
      target_id = google_clouddeploy_target.production.name
      profiles  = ["prod"]
      strategy {
        standard {
          verify = var.enable_prod_verify
        }
      }
    }
  }

  depends_on = [google_project_service.clouddeploy]
}
