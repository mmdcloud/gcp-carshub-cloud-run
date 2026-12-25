locals {
  dev_location           = coalesce(var.dev_location, var.location)
  prod_location          = coalesce(var.prod_location, var.location)
  cloud_run_sa_email     = coalesce(var.cloud_run_sa_email, "carshub-cloud-run-sa-${var.environment}@${var.project_id}.iam.gserviceaccount.com")
  function_source_bucket = coalesce(var.function_source_bucket, "carshub-media-code-${var.environment}")
  function_dev_sa_email  = coalesce(var.function_dev_sa_email, "carshub-function-app-sa-dev@${var.project_id}.iam.gserviceaccount.com")
  function_prod_sa_email = coalesce(var.function_prod_sa_email, "carshub-function-app-sa-prod@${var.project_id}.iam.gserviceaccount.com")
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
    "roles/cloudfunctions.viewer",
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

module "carshub_binary_auth" {
  source                    = "../modules/binary_auth"
  project_id                = var.project_id
  kms_location              = var.binauthz_kms_location
  key_ring_name             = "carshub-binauthz-kr-${var.environment}"
  crypto_key_name           = "carshub-binauthz-key-${var.environment}"
  note_id                   = "carshub-binauthz-note-${var.environment}"
  attestor_name             = "carshub-attestor-${var.environment}"
  attester_service_accounts = [module.carshub_cloudbuild_service_account.sa_email]
  manage_project_policy     = var.manage_binauthz_policy
  enforcement_mode          = var.binauthz_enforcement_mode
  admission_whitelist_patterns = concat(
    ["us-docker.pkg.dev/cloudrun/container/*"],
    [for region in distinct([local.dev_location, local.prod_location]) : "${region}-docker.pkg.dev/${var.project_id}/gcf-artifacts/**"]
  )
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
    _PROJECT_ID               = var.project_id
    _ENVIRONMENT              = var.environment
    _REGION                   = local.dev_location
    _PIPELINE_REGION          = var.location
    _DEV_REGION               = local.dev_location
    _PROD_REGION              = local.prod_location
    _DELIVERY_PIPELINE        = google_clouddeploy_delivery_pipeline.frontend_pipeline.name
    _APP_DIR                  = "src/frontend"
    _BACKEND_IP_ADDRESS       = var.backend_lb_ip
    _PROD_BACKEND_IP          = var.prod_backend_lb_ip
    _CDN_IP_ADDRESS           = var.cdn_lb_ip
    _PROD_CDN_IP              = var.prod_cdn_lb_ip
    _SMOKE_TEST_URL           = var.frontend_lb_ip != "" ? "http://${var.frontend_lb_ip}/auth/signin" : ""
    _BINAUTHZ_ATTESTOR        = module.carshub_binary_auth.attestor_name
    _BINAUTHZ_KMS_KEY_VERSION = module.carshub_binary_auth.kms_key_version_id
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
    _PROJECT_ID               = var.project_id
    _ENVIRONMENT              = var.environment
    _REGION                   = local.dev_location
    _PIPELINE_REGION          = var.location
    _DEV_REGION               = local.dev_location
    _PROD_REGION              = local.prod_location
    _DELIVERY_PIPELINE        = google_clouddeploy_delivery_pipeline.backend_pipeline.name
    _APP_DIR                  = "src/backend/api"
    _DEV_DB_IP                = var.dev_db_ip
    _PROD_DB_IP               = var.prod_db_ip
    _SMOKE_TEST_URL           = var.backend_lb_ip != "" ? "http://${var.backend_lb_ip}/" : ""
    _BINAUTHZ_ATTESTOR        = module.carshub_binary_auth.attestor_name
    _BINAUTHZ_KMS_KEY_VERSION = module.carshub_binary_auth.kms_key_version_id
  }
  service_account = module.carshub_cloudbuild_service_account.id
}

module "carshub_cloudbuild_function_trigger" {
  source         = "../modules/cloudbuild"
  trigger_name   = "carshub-function-trigger-${var.environment}"
  location       = var.location
  repo_name      = "mmdcloud-gcp-carshub-cloud-run"
  source_uri     = "https://github.com/mmdcloud/gcp-carshub-cloud-run"
  source_ref     = "^master$"
  repo_type      = "GITHUB"
  filename       = "src/backend/cloud-run-function/cloudbuild.yaml"
  included_files = ["src/backend/cloud-run-function/**"]
  substitutions = {
    _PROJECT_ID        = var.project_id
    _ENVIRONMENT       = var.environment
    _REGION            = local.dev_location
    _PIPELINE_REGION   = var.location
    _DEV_REGION        = local.dev_location
    _DELIVERY_PIPELINE = google_clouddeploy_delivery_pipeline.function_pipeline.name
    _APP_DIR           = "src/backend/cloud-run-function"
    _SOURCE_BUCKET     = local.function_source_bucket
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

resource "google_project_iam_member" "clouddeploy_functions_developer" {
  project = var.project_id
  role    = "roles/cloudfunctions.developer"
  member  = "serviceAccount:${google_service_account.clouddeploy_runner.email}"
}

resource "google_project_iam_member" "clouddeploy_eventarc_developer" {
  project = var.project_id
  role    = "roles/eventarc.developer"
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

# Custom Target Type for Cloud Run Functions (Gen 2)
resource "google_clouddeploy_custom_target_type" "cloudfunctions_gen2" {
  project     = var.project_id
  location    = var.location
  name        = "cloudfunctions-gen2"
  description = "Custom target type for deploying Cloud Run functions (2nd gen)"

  custom_actions {
    render_action = "render-cloudfunction"
    deploy_action = "deploy-cloudfunction"
  }

  depends_on = [google_project_service.clouddeploy]
}

# Dev Cloud Run Function Target
resource "google_clouddeploy_target" "dev_function" {
  project          = var.project_id
  location         = var.location
  name             = "dev-fn"
  description      = "Dev Cloud Run function target"
  require_approval = false

  custom_target {
    custom_target_type = google_clouddeploy_custom_target_type.cloudfunctions_gen2.name
  }

  deploy_parameters = {
    "customTarget/functionName"   = "carshub-media-function-dev"
    "customTarget/functionRegion" = local.dev_location
    "customTarget/triggerTopic"   = "carshub-media-bucket-events-dev"
    "customTarget/serviceAccount" = local.function_dev_sa_email
  }

  execution_configs {
    usages          = ["RENDER", "DEPLOY"]
    service_account = google_service_account.clouddeploy_runner.email
  }

  depends_on = [google_project_service.clouddeploy]
}

# Production Cloud Run Function Target (manual approval required)
resource "google_clouddeploy_target" "prod_function" {
  project          = var.project_id
  location         = var.location
  name             = "prod-fn"
  description      = "Production Cloud Run function target"
  require_approval = true

  custom_target {
    custom_target_type = google_clouddeploy_custom_target_type.cloudfunctions_gen2.name
  }

  deploy_parameters = {
    "customTarget/functionName"   = "carshub-media-function-prod"
    "customTarget/functionRegion" = local.prod_location
    "customTarget/triggerTopic"   = "carshub-media-bucket-events-prod"
    "customTarget/serviceAccount" = local.function_prod_sa_email
  }

  execution_configs {
    usages          = ["RENDER", "DEPLOY"]
    service_account = google_service_account.clouddeploy_runner.email
  }

  depends_on = [google_project_service.clouddeploy]
}

# Cloud Run Function Delivery Pipeline: dev-fn -> prod-fn (with approval)
resource "google_clouddeploy_delivery_pipeline" "function_pipeline" {
  project         = var.project_id
  location        = var.location
  name            = "function-delivery-pipeline"
  description     = "Cloud Run function dev to production promotion pipeline"
  deletion_policy = "DELETE"

  serial_pipeline {
    stages {
      target_id = google_clouddeploy_target.dev_function.name
    }

    stages {
      target_id = google_clouddeploy_target.prod_function.name
    }
  }

  depends_on = [google_project_service.clouddeploy]
}
