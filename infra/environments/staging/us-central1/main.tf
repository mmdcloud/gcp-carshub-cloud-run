# -----------------------------------------------------------------------------------------
# Registering vault provider
# -----------------------------------------------------------------------------------------
data "vault_generic_secret" "sql" {
  path = "secret/sql"
}

data "google_dns_managed_zone" "zone" {
  name = "mohitd"
}

# -----------------------------------------------------------------------------------------
# Getting project information
# -----------------------------------------------------------------------------------------
data "google_project" "project" {}
data "google_storage_project_service_account" "carshub_gcs_account" {}

# -----------------------------------------------------------------------------------------
# Enabling APIS
# -----------------------------------------------------------------------------------------
module "carshub_apis" {
  source = "../../../modules/apis"
  apis = [
    "servicenetworking.googleapis.com",
    "vpcaccess.googleapis.com",
    "compute.googleapis.com",
    "secretmanager.googleapis.com",
    "artifactregistry.googleapis.com",
    "run.googleapis.com",
    "cloudfunctions.googleapis.com",
    "eventarc.googleapis.com",
    "sqladmin.googleapis.com",
    "binaryauthorization.googleapis.com",
    "storagetransfer.googleapis.com"
  ]
  disable_on_destroy = false
  project_id         = data.google_project.project.project_id
}

# -----------------------------------------------------------------------------------------
# VPC
# -----------------------------------------------------------------------------------------
module "carshub_vpc" {
  source                          = "../../../modules/vpc"
  vpc_name                        = "carshub-vpc-${var.environment}"
  delete_default_routes_on_create = false
  auto_create_subnetworks         = false
  routing_mode                    = "REGIONAL"
  subnets = [
    {
      name                     = "carshub-frontend-cloud-run-subnet-${var.environment}"
      region                   = var.location
      private_ip_google_access = true
      ip_cidr_range            = "10.10.0.0/24"
    },
    {
      name                     = "carshub-backend-cloud-run-subnet-${var.environment}"
      region                   = var.location
      private_ip_google_access = true
      ip_cidr_range            = "10.20.0.0/24"
    },
    {
      name                     = "carshub-media-update-function-subnet-${var.environment}"
      region                   = var.location
      private_ip_google_access = true
      ip_cidr_range            = "10.30.0.0/24"
    }
  ]
  firewall_data = [
    {
      name               = "carshub-allow-run-to-sql-${var.environment}"
      description        = "Allow Cloud Run / Function subnets to reach Cloud SQL private IP"
      priority           = 1000
      source_ranges      = ["10.20.0.0/24", "10.30.0.0/24"]
      destination_ranges = ["${module.carshub_db.db_ip_address}/32"]
      allow_list         = [{ protocol = "tcp", ports = ["3306"] }]
    }
  ]
}

# -----------------------------------------------------------------------------------------
# Serverless VPC Connectors
# -----------------------------------------------------------------------------------------
module "carshub_vpc_connectors" {
  source   = "../../../modules/network/vpc-connector"
  vpc_name = module.carshub_vpc.vpc_name
  serverless_vpc_connectors = [
    {
      name          = "carshub-connector-${var.environment}"
      ip_cidr_range = "10.8.0.0/28"
      min_instances = 2
      max_instances = 3
      machine_type  = "e2-micro"
    }
  ]
}

# -----------------------------------------------------------------------------------------
# Service Accounts
# -----------------------------------------------------------------------------------------
module "carshub_function_app_service_account" {
  source        = "../../../modules/service-account"
  account_id    = "carshub-function-app-sa-${var.environment}"
  display_name  = "CarsHub Service Account"
  project_id    = data.google_project.project.project_id
  member_prefix = "serviceAccount"
  permissions = [
    "roles/run.invoker",
    "roles/eventarc.eventReceiver",
    "roles/cloudsql.client",
    "roles/artifactregistry.reader",
    # "roles/secretmanager.secretAccessor",
    # "roles/pubsub.publisher"
  ]
}

module "carshub_cloudbuild_service_account" {
  source        = "../../../modules/service-account"
  account_id    = "carshub-cloudbuild-sa-${var.environment}"
  display_name  = "CarsHub Cloudbuild Service Account"
  project_id    = data.google_project.project.project_id
  member_prefix = "serviceAccount"
  permissions = [
    "roles/cloudbuild.builds.builder",
    "roles/run.developer",
    "roles/logging.logWriter",
    # "roles/iam.serviceAccountUser",
    # "roles/artifactregistry.reader",
    "roles/artifactregistry.writer"
  ]
}

module "carshub_cloud_run_service_account" {
  source        = "../../../modules/service-account"
  account_id    = "carshub-cloud-run-sa-${var.environment}"
  display_name  = "CarsHub Cloud Run Service Account"
  project_id    = data.google_project.project.project_id
  member_prefix = "serviceAccount"
  permissions = [
    # "roles/secretmanager.secretAccessor",
    # "roles/storage.objectAdmin",
    # "roles/iam.serviceAccountTokenCreator",
    "roles/cloudsql.client"
  ]
}

# -----------------------------------------------------------------------------------------
# Pub/Sub Configuration
# -----------------------------------------------------------------------------------------
resource "google_pubsub_topic_iam_member" "binding" {
  topic  = module.carshub_media_bucket_pubsub.topic_id
  role   = "roles/pubsub.publisher"
  member = "serviceAccount:${data.google_storage_project_service_account.carshub_gcs_account.email_address}"
}

module "carshub_media_bucket_pubsub" {
  source     = "../../../modules/pubsub"
  topic_name = "carshub-media-bucket-events-${var.environment}"
}

# -----------------------------------------------------------------------------------------
# Artifact Registry Configuration
# -----------------------------------------------------------------------------------------
module "carshub_frontend_artifact_registry" {
  source        = "../../../modules/artifact-registry"
  project_id    = var.project_id
  artifact_type = "DOCKER"
  location      = var.location
  description   = "CarHub frontend repository"
  repository_id = "carshub-frontend-${var.environment}"
  depends_on    = [module.carshub_apis]
}

module "carshub_backend_artifact_registry" {
  source        = "../../../modules/artifact-registry"
  project_id    = var.project_id
  artifact_type = "DOCKER"
  location      = var.location
  description   = "CarHub backend repository"
  repository_id = "carshub-backend-${var.environment}"
  depends_on    = [module.carshub_db, module.carshub_apis]
}

# -----------------------------------------------------------------------------------------
# Google Cloud Storage (GCS) Configuration
# -----------------------------------------------------------------------------------------
module "carshub_media_bucket" {
  source     = "../../../modules/gcs"
  project_id = var.project_id
  location   = var.location
  name       = "carshub-media-${var.environment}"
  cors = [
    {
      origin          = ["*"]
      max_age_seconds = 3600
      method          = ["GET", "POST", "PUT", "DELETE"]
      response_header = ["*"]
    }
  ]
  versioning = true
  lifecycle_rules = [
    {
      condition = {
        age = 1
      }
      action = {
        type          = "AbortIncompleteMultipartUpload"
        storage_class = null
      }
    },
    {
      condition = {
        age = 1095
      }
      action = {
        storage_class = "ARCHIVE"
        type          = "SetStorageClass"
      }
    }
  ]
  contents = [
    {
      name        = "images/"
      content     = " "
      source_path = ""
    },
    {
      name        = "documents/"
      content     = " "
      source_path = ""
    }
  ]
  notifications = [
    {
      payload_format = "JSON_API_V1"
      topic_id       = module.carshub_media_bucket_pubsub.topic_id
    }
  ]
  force_destroy               = true # false for production
  uniform_bucket_level_access = true
  depends_on = [
    google_pubsub_topic_iam_member.binding
  ]
}

module "carshub_media_bucket_code" {
  source     = "../../../modules/gcs"
  project_id = var.project_id
  location   = var.location
  name       = "carshub-media-code-${var.environment}"
  cors       = []
  contents = [
    {
      name        = "carshub_media_function_code.zip"
      source_path = "${path.root}/../../../files/carshub_media_function_code.zip"
      content     = ""
    }
  ]
  force_destroy               = true # false for production
  uniform_bucket_level_access = true
}

# Cloud storage IAM binding
# resource "google_storage_bucket_iam_member" "cdn_sa_access" {
#   bucket = module.carshub_media_bucket.bucket_name
#   role   = "roles/storage.objectViewer"
#   member = "serviceAccount:service-${data.google_project.project.number}@cloud-cdn-fill.iam.gserviceaccount.com"

#   # ✅ CRITICAL: Wait for backend to create the service account
#   depends_on = [
#     google_compute_backend_bucket.media_backend
#   ]
# }

# resource "google_storage_bucket_iam_member" "backend_access" {
#   bucket = module.carshub_media_bucket.bucket_name
#   role   = "roles/storage.objectAdmin"
#   member = "serviceAccount:${module.carshub_cloud_run_service_account.sa_email}"
# }

# resource "google_storage_bucket_iam_binding" "storage_iam_binding" {
#   bucket = module.carshub_media_bucket.bucket_name
#   role   = "roles/storage.objectViewer"

#   members = [
#     "allUsers"
#   ]
# }

resource "google_storage_bucket_iam_member" "backend_access" {
  bucket = module.carshub_media_bucket.bucket_name
  role   = "roles/storage.objectAdmin"
  member = "serviceAccount:${module.carshub_cloud_run_service_account.sa_email}"
}

# CDN reads from the private bucket
resource "google_storage_bucket_iam_member" "cdn_sa_access" {
  bucket = module.carshub_media_bucket.bucket_name
  role   = "roles/storage.objectViewer"
  member = "serviceAccount:service-${data.google_project.project.number}@cloud-cdn-fill.iam.gserviceaccount.com"

  depends_on = [module.carshub_cdn]
}

# -----------------------------------------------------------------------------------------
# CDN Configuration
# -----------------------------------------------------------------------------------------
module "carshub_cdn" {
  source     = "../../../modules/lb"
  project_id = var.project_id
  name       = "carshub-media-cdn-${var.environment}"

  backend_buckets = {
    website = {
      is_default  = true
      enable_cdn  = true
      bucket_name = module.carshub_media_bucket.bucket_name
    }
  }

  enable_ssl              = false
  enable_http             = true
  managed_ssl_certificate = false
  enable_cloud_armor      = false
  depends_on              = [module.carshub_media_bucket]
}

# -----------------------------------------------------------------------------------------
# Secret Manager Configuration
# -----------------------------------------------------------------------------------------
module "carshub_sql_password_secret" {
  source              = "../../../modules/secret-manager"
  is_regional         = false
  deletion_protection = false # true for production
  secret_data         = tostring(data.vault_generic_secret.sql.data["password"])
  secret_id           = "carshub-db-password-secret-${var.environment}"
  depends_on          = [module.carshub_apis]
}

module "carshub_sql_username_secret" {
  source              = "../../../modules/secret-manager"
  is_regional         = false
  deletion_protection = false # true for production
  secret_data         = tostring(data.vault_generic_secret.sql.data["username"])
  secret_id           = "carshub-db-username-secret-${var.environment}"
  depends_on          = [module.carshub_apis]
}

# Secrets: per-secret access instead of project-wide
resource "google_secret_manager_secret_iam_member" "run_sa_password" {
  secret_id = module.carshub_sql_password_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${module.carshub_cloud_run_service_account.sa_email}"
}

resource "google_secret_manager_secret_iam_member" "run_sa_username" {
  secret_id = module.carshub_sql_username_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${module.carshub_cloud_run_service_account.sa_email}"
}

resource "google_secret_manager_secret_iam_member" "function_sa_password" {
  secret_id = module.carshub_sql_password_secret.secret_id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${module.carshub_function_app_service_account.sa_email}"
}

# Cloud Build may only act as the Cloud Run SA, not any SA in the project
resource "google_service_account_iam_member" "cloudbuild_act_as_run_sa" {
  service_account_id = "projects/${var.project_id}/serviceAccounts/${module.carshub_cloud_run_service_account.sa_email}"
  role               = "roles/iam.serviceAccountUser"
  member             = "serviceAccount:${module.carshub_cloudbuild_service_account.sa_email}"
}

# -----------------------------------------------------------------------------------------
# Cloud SQL Configuration
# -----------------------------------------------------------------------------------------
module "carshub_db" {
  source                      = "../../../modules/cloud-sql"
  name                        = "carshub-db-instance-${var.environment}"
  db_name                     = "carshub-${var.environment}"
  db_user                     = module.carshub_sql_username_secret.secret_data
  db_version                  = "MYSQL_8_0"
  location                    = var.location
  tier                        = "db-f1-micro" # db-custom-2-8192
  availability_type           = "ZONAL"
  disk_size                   = 10 # GB
  disk_type                   = "PD_SSD"
  disk_autoresize             = true
  disk_autoresize_limit       = 50 # GB
  ipv4_enabled                = false
  deletion_protection_enabled = false # true for production

  backup_configuration = [
    {
      enabled                        = true
      binary_log_enabled             = true
      start_time                     = "03:00"
      location                       = var.location
      point_in_time_recovery_enabled = false
      backup_retention_settings = [
        {
          retained_backups = 30
          retention_unit   = "COUNT"
        }
      ]
    }
  ]

  database_flags = [
    {
      name  = "general_log"
      value = "off"
    },
    {
      name  = "log_queries_not_using_indexes"
      value = "on"
    },
    {
      name  = "skip_show_database"
      value = "on"
    },
    {
      name  = "slow_query_log"
      value = "on"
    },
    {
      name  = "long_query_time"
      value = "2"
    },
    {
      name  = "log_output"
      value = "FILE"
    }
  ]

  vpc_self_link = module.carshub_vpc.self_link
  vpc_id        = module.carshub_vpc.vpc_id
  password      = module.carshub_sql_password_secret.secret_data
  depends_on    = [module.carshub_sql_password_secret]
}

# -----------------------------------------------------------------------------------------
# Cloud Run Configuration
# -----------------------------------------------------------------------------------------
module "carshub_run_iam_permissions" {
  source = "../../../modules/cloud-run-iam"
  members = [
    module.carshub_backend_service.service_name,
    module.carshub_frontend_service.service_name
  ]
}

module "carshub_frontend_service" {
  source                           = "../../../modules/cloud-run"
  project_id                       = var.project_id
  type                             = "SERVICE"
  deletion_protection              = false # true for production
  ingress                          = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  service_account                  = module.carshub_cloud_run_service_account.sa_email
  location                         = var.location
  min_instance_count               = 2
  max_instance_count               = 5
  max_instance_request_concurrency = 80
  name                             = "carshub-frontend-service-${var.environment}"
  volumes                          = []

  vpc_access = {
    # vpc_connector_name = module.carshub_vpc_connectors.vpc_connectors[0].id
    egress             = "PRIVATE_RANGES_ONLY"
    vpc_connector_name = module.carshub_vpc_connectors.vpc_connectors[0].id
    # network_interfaces = [
    #   {
    #     network    = module.carshub_vpc.vpc_id
    #     subnetwork = module.carshub_vpc.subnets["carshub-frontend-cloud-run-subnet-${var.environment}"].name
    #   }
    # ]
  }

  traffic = [
    {
      traffic_type         = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
      traffic_type_percent = 100
    }
  ]

  containers = [
    {
      ports = [
        {
          container_port = 3000
          name           = "http1"
        }
      ]
      env               = []
      volume_mounts     = []
      cpu_idle          = true
      startup_cpu_boost = true
      image             = var.frontend_image
      # "${var.location}-docker.pkg.dev/${data.google_project.project.project_id}/carshub-frontend-${var.environment}/carshub-frontend:latest"
    }
  ]
  depends_on = [module.carshub_frontend_artifact_registry, module.carshub_apis, module.carshub_cloud_run_service_account]
}

module "carshub_backend_service" {
  source                           = "../../../modules/cloud-run"
  project_id                       = var.project_id
  type                             = "SERVICE"
  name                             = "carshub-backend-service-${var.environment}"
  deletion_protection              = false # true for production
  ingress                          = "INGRESS_TRAFFIC_INTERNAL_LOAD_BALANCER"
  service_account                  = module.carshub_cloud_run_service_account.sa_email
  location                         = var.location
  min_instance_count               = 2
  max_instance_count               = 5
  max_instance_request_concurrency = 80

  vpc_access = {
    egress             = "PRIVATE_RANGES_ONLY"
    vpc_connector_name = module.carshub_vpc_connectors.vpc_connectors[0].id
    # network_interfaces = [
    #   {
    #     network    = module.carshub_vpc.vpc_id
    #     subnetwork = module.carshub_vpc.subnets["carshub-backend-cloud-run-subnet-${var.environment}"].name
    #   }
    # ]
  }

  volumes = [
    {
      name = "cloudsql"
      cloud_sql_instance = {
        instances = [module.carshub_db.db_connection_name]
      }
    }
  ]

  traffic = [
    {
      traffic_type         = "TRAFFIC_TARGET_ALLOCATION_TYPE_LATEST"
      traffic_type_percent = 100
    }
  ]

  containers = [
    {
      image = var.backend_image
      # "${var.location}-docker.pkg.dev/${data.google_project.project.project_id}/carshub-backend-${var.environment}/carshub-backend:latest"
      cpu_idle          = true
      startup_cpu_boost = true
      volume_mounts = [
        {
          name       = "cloudsql"
          mount_path = "/cloudsql"
        }
      ]
      ports = [
        {
          container_port = 3000
          name           = "http1"
        }
      ]
      env = [
        {
          name         = "DB_PATH"
          value        = module.carshub_db.db_ip_address
          value_source = []
        },
        {
          name         = "ENV"
          value        = var.environment
          value_source = []
        },
        {
          name  = "UN"
          value = ""
          value_source = [
            {
              secret_key_ref = [
                {
                  secret  = module.carshub_sql_username_secret.secret_id
                  version = "latest"
                }
              ]
            }
          ]
        },
        {
          name  = "CREDS"
          value = ""
          value_source = [
            {
              secret_key_ref = [
                {
                  secret  = module.carshub_sql_password_secret.secret_id
                  version = "latest"
                }
              ]
            }
          ]
        }
      ]
    }
  ]
  depends_on = [module.carshub_apis, module.carshub_sql_password_secret, module.carshub_backend_artifact_registry, module.carshub_cloud_run_service_account]
}

# -----------------------------------------------------------------------------------------
# Cloud Function Configuration
# -----------------------------------------------------------------------------------------
module "carshub_media_update_function" {
  source               = "../../../modules/cloud-run-function/event-function"
  function_name        = "carshub-media-function-${var.environment}"
  function_description = "A function to update media details in SQL database after the upload trigger"
  location             = var.location
  project_id           = var.project_id

  build_config = {
    handler = "handler"
    runtime = "python312"
    storage_source = {
      bucket = module.carshub_media_bucket_code.bucket_name
      object = module.carshub_media_bucket_code.bucket_objects["carshub_media_function_code.zip"].name
    }
  }

  service_config = {
    max_instance_count               = 10
    min_instance_count               = 2
    available_memory                 = "256M"
    timeout_seconds                  = 60
    max_instance_request_concurrency = 80
    service_environment_variables = {
      DB_USER     = module.carshub_db.db_user
      DB_NAME     = module.carshub_db.db_name
      SECRET_NAME = module.carshub_sql_password_secret.name
      DB_PATH     = module.carshub_db.db_ip_address
    }
    available_cpu                  = "1" # <-- Changed from "4" to "1"
    ingress_settings               = "ALLOW_INTERNAL_ONLY"
    all_traffic_on_latest_revision = true
    service_account_email          = module.carshub_function_app_service_account.sa_email
    vpc_connector                  = module.carshub_vpc_connectors.vpc_connectors[0].id
    vpc_connector_egress_settings  = "PRIVATE_RANGES_ONLY"

    # direct_vpc_egress = "VPC_EGRESS_PRIVATE_RANGES_ONLY"
    # direct_vpc_network_interface = [
    #   {
    #     network    = module.carshub_vpc.vpc_id
    #     subnetwork = module.carshub_vpc.subnets["carshub-media-update-function-subnet-${var.environment}"].name
    #   }
    # ]
  }

  event_trigger = {
    service_account_email = module.carshub_function_app_service_account.sa_email
    event_type            = "google.cloud.pubsub.topic.v1.messagePublished"
    pubsub_topic          = module.carshub_media_bucket_pubsub.topic_id
    retry_policy          = "RETRY_POLICY_RETRY"
    event_filters         = []
  }

  depends_on = [module.carshub_function_app_service_account]
}

# -----------------------------------------------------------------------------------------
# Network endpoint groups Configuration
# -----------------------------------------------------------------------------------------
module "carshub_frontend_service_neg" {
  source     = "../../../modules/network_endpoint_groups/serverless_neg"
  project_id = var.project_id
  region     = var.location
  neg_name   = "carshub-frontend-service-neg-${var.environment}"

  cloud_run = {
    service = module.carshub_frontend_service.service_name
  }
}

module "carshub_backend_service_neg" {
  source     = "../../../modules/network_endpoint_groups/serverless_neg"
  project_id = var.project_id
  region     = var.location
  neg_name   = "carshub-backend-service-neg-${var.environment}"

  cloud_run = {
    service = module.carshub_backend_service.service_name
  }
}

# -----------------------------------------------------------------------------------------
# Load Balancer Configuration
# -----------------------------------------------------------------------------------------
module "carshub_frontend_service_lb" {
  source                   = "../../../modules/lb"
  project_id               = var.project_id
  name                     = "carshub-frontend-lb-${var.environment}"
  load_balancer_type       = "EXTERNAL"
  region                   = var.location
  create_proxy_only_subnet = false

  backends = {
    lb = {
      is_default          = true
      protocol            = "HTTP"
      port_name           = "http"
      is_serverless_neg   = true
      manage_health_check = false
      groups = [
        { group = module.carshub_frontend_service_neg.id }
      ]
    }
  }
  enable_ssl              = false
  enable_http             = true
  managed_ssl_certificate = false
  enable_cloud_armor      = false
  depends_on              = [module.carshub_frontend_service]
}

module "carshub_backend_service_lb" {
  source                   = "../../../modules/lb"
  project_id               = var.project_id
  name                     = "carshub-backend-lb-${var.environment}"
  load_balancer_type       = "EXTERNAL"
  region                   = var.location
  create_proxy_only_subnet = false

  backends = {
    lb = {
      is_default          = true
      protocol            = "HTTP"
      port_name           = "http"
      is_serverless_neg   = true
      enable_health_check = false
      groups = [
        { group = module.carshub_backend_service_neg.id }
      ]
    }
  }

  enable_ssl              = false
  enable_http             = true
  managed_ssl_certificate = false
  enable_cloud_armor      = false
  depends_on              = [module.carshub_backend_service]
}

# --------------------------------------------------------------------------
# DNS Configuration
# --------------------------------------------------------------------------
resource "google_dns_record_set" "carshub_frontend_dns_record" {
  name = "frontend-${var.environment}.${data.google_dns_managed_zone.zone.dns_name}"
  type = "A"
  ttl  = 300

  managed_zone = data.google_dns_managed_zone.zone.name

  rrdatas = [module.carshub_frontend_service_lb.lb_ip_address]
}

resource "google_dns_record_set" "carshub_backend_dns_record" {
  name = "backend-${var.environment}.${data.google_dns_managed_zone.zone.dns_name}"
  type = "A"
  ttl  = 300

  managed_zone = data.google_dns_managed_zone.zone.name

  rrdatas = [module.carshub_backend_service_lb.lb_ip_address]
}

# -----------------------------------------------------------------------------------------
# CloudBuild Configuration
# -----------------------------------------------------------------------------------------
module "carshub_cloudbuild_frontend_trigger" {
  source         = "../../../modules/cloudbuild"
  trigger_name   = "carshub-frontend-trigger-${var.environment}"
  location       = var.location
  repo_name      = "mmdcloud-gcp-carshub-cloud-run"
  source_uri     = "https://github.com/mmdcloud/gcp-carshub-cloud-run"
  source_ref     = "^master$"
  repo_type      = "GITHUB"
  filename       = "src/frontend/cloudbuild.yaml"
  included_files = ["src/frontend/**"]
  substitutions = {
    _PROJECT_ID         = data.google_project.project.project_id
    _ENVIRONMENT        = var.environment
    _REGION             = var.location
    _APP_DIR            = "src/frontend"
    _BACKEND_IP_ADDRESS = module.carshub_backend_service_lb.lb_ip_address
    _CDN_IP_ADDRESS     = module.carshub_cdn.lb_ip_address
    _SMOKE_TEST_URL     = "http://${module.carshub_frontend_service_lb.lb_ip_address}/auth/signin"
  }
  service_account = module.carshub_cloudbuild_service_account.id
}

module "carshub_cloudbuild_backend_trigger" {
  source         = "../../../modules/cloudbuild"
  trigger_name   = "carshub-backend-trigger-${var.environment}"
  location       = var.location
  repo_name      = "mmdcloud-gcp-carshub-cloud-run"
  source_uri     = "https://github.com/mmdcloud/gcp-carshub-cloud-run"
  source_ref     = "^master$"
  repo_type      = "GITHUB"
  filename       = "src/backend/api/cloudbuild.yml"
  included_files = ["src/backend/api/**"]
  substitutions = {
    _PROJECT_ID     = data.google_project.project.project_id
    _ENVIRONMENT    = var.environment
    _REGION         = var.location
    _APP_DIR        = "src/backend/api"
    _SMOKE_TEST_URL = "http://${module.carshub_backend_service_lb.lb_ip_address}/"
  }
  service_account = module.carshub_cloudbuild_service_account.id
}

# -----------------------------------------------------------------------------------------
# Uptime Checks Configuration
# -----------------------------------------------------------------------------------------
module "frontend_uptime_check" {
  source              = "../../../modules/observability/uptime_checks"
  display_name        = "Frontend Uptime Check"
  timeout             = "30s"
  period              = "60s"
  http_path           = "/auth/signin"
  http_port           = "80"
  http_request_method = "GET"
  http_validate_ssl   = false
  resource_type       = "uptime_url"
  resource_host       = module.carshub_frontend_service_lb.lb_ip_address
  checker_type        = "STATIC_IP_CHECKERS"
}

module "backend_uptime_check" {
  source              = "../../../modules/observability/uptime_checks"
  display_name        = "Backend Uptime Check"
  timeout             = "30s"
  period              = "60s"
  http_path           = "/"
  http_port           = "80"
  http_request_method = "GET"
  http_validate_ssl   = false
  resource_type       = "uptime_url"
  resource_host       = module.carshub_backend_service_lb.lb_ip_address
  checker_type        = "STATIC_IP_CHECKERS"
}

# -----------------------------------------------------------------------------------------
# Email notification channel
# -----------------------------------------------------------------------------------------
resource "google_monitoring_notification_channel" "email_alerts" {
  display_name = "Email Alerts"
  type         = "email"
  labels = {
    email_address = var.notification_channel_email
  }
  enabled = true
}

# -----------------------------------------------------------------------------------------
# Observability Metrics for Production Monitoring
# -----------------------------------------------------------------------------------------
module "http_4xx_errors" {
  source       = "../../../modules/observability/metrics"
  name         = "http_4xx_errors"
  filter       = <<-EOT
    resource.type="http_load_balancer"
    httpRequest.status>=400
    httpRequest.status<500
  EOT
  metric_kind  = "DELTA"
  value_type   = "INT64"
  display_name = "HTTP 4xx Errors"
  label_extractors = {
    "url_map" = "EXTRACT(resource.labels.url_map_name)"
  }
}

# HTTP 5xx errors
module "http_5xx_errors" {
  source       = "../../../modules/observability/metrics"
  name         = "http_5xx_errors"
  filter       = <<-EOT
    resource.type="http_load_balancer"
    httpRequest.status>=500
  EOT
  metric_kind  = "DELTA"
  value_type   = "INT64"
  display_name = "HTTP 5xx Errors"
  label_extractors = {
    "url_map" = "EXTRACT(resource.labels.url_map_name)"
  }
}

# Database connection errors (log-based)
module "database_connection_errors" {
  source           = "../../../modules/observability/metrics"
  name             = "database_connection_errors"
  filter           = <<-EOT
    resource.type="cloudsql_database"
    severity="ERROR"
    textPayload:"connection"
  EOT
  metric_kind      = "DELTA"
  value_type       = "INT64"
  display_name     = "Database Connection Errors"
  label_extractors = {}
}

# Database slow queries (log-based — textPayload OR not allowed, use two separate filters or single match)
module "database_slow_queries" {
  source       = "../../../modules/observability/metrics"
  name         = "database_slow_queries"
  filter       = <<-EOT
    resource.type="cloudsql_database"
    logName:"cloudsql.googleapis.com%2Fmysql-slow.log"
  EOT
  metric_kind  = "DELTA"
  value_type   = "INT64"
  display_name = "Database Slow Queries"
  label_extractors = {
    "database_id" = "EXTRACT(resource.labels.database_id)"
  }
}

# Cloud Armor blocked requests (log-based)
module "cloud_armor_blocked_requests" {
  source       = "../../../modules/observability/metrics"
  name         = "cloud_armor_blocked_requests"
  filter       = <<-EOT
    resource.type="http_load_balancer"
    jsonPayload.enforcedSecurityPolicy.outcome="DENY"
  EOT
  metric_kind  = "DELTA"
  value_type   = "INT64"
  display_name = "Cloud Armor Blocked Requests"
  label_extractors = {
    "policy_name" = "EXTRACT(jsonPayload.enforcedSecurityPolicy.name)"
  }
}

# Application errors (log-based)
module "application_errors" {
  source       = "../../../modules/observability/metrics"
  name         = "application_errors"
  filter       = <<-EOT
    resource.type="cloud_run_revision"
    severity="ERROR"
  EOT
  metric_kind  = "DELTA"
  value_type   = "INT64"
  display_name = "Application Errors"
  label_extractors = {
    "service_name" = "EXTRACT(resource.labels.service_name)"
  }
}

# Cloud Function errors (log-based)
module "function_errors" {
  source           = "../../../modules/observability/metrics"
  name             = "function_errors"
  filter           = <<-EOT
    resource.type="cloud_run_revision"
    resource.labels.service_name="carshub-media-function-${var.environment}"
    severity="ERROR"
  EOT
  metric_kind      = "DELTA"
  value_type       = "INT64"
  display_name     = "Cloud Function Errors"
  label_extractors = {}
}

# LB request count (log-based)
module "lb_request_count" {
  source       = "../../../modules/observability/metrics"
  name         = "lb_request_count"
  filter       = <<-EOT
    resource.type="http_load_balancer"
    httpRequest.requestMethod!=""
  EOT
  metric_kind  = "DELTA"
  value_type   = "INT64"
  display_name = "Load Balancer Request Count"
  label_extractors = {
    "url_map" = "EXTRACT(resource.labels.url_map_name)"
  }
}

# -----------------------------------------------------------------------------------------
# Alert Policies
# -----------------------------------------------------------------------------------------

# Cloud Run — CPU (native metric, GAUGE/DISTRIBUTION → ALIGN_PERCENTILE_99)
module "cloud_run_high_cpu_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Cloud Run High CPU Utilization"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "CPU Utilization > 80%"
      filter          = "resource.type=\"cloud_run_revision\" AND metric.type=\"run.googleapis.com/container/cpu/utilizations\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.80

      aggregations = {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_PERCENTILE_99"
        cross_series_reducer = "REDUCE_MEAN"
        group_by_fields      = ["resource.labels.service_name"]
      }
    }
  ]
}

# Cloud Run — Memory (native metric, GAUGE/DISTRIBUTION → ALIGN_PERCENTILE_99)
module "cloud_run_high_memory_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Cloud Run High Memory Utilization"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "Memory Utilization > 85%"
      filter          = "resource.type=\"cloud_run_revision\" AND metric.type=\"run.googleapis.com/container/memory/utilizations\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.85

      aggregations = {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_PERCENTILE_99"
        cross_series_reducer = "REDUCE_MEAN"
        group_by_fields      = ["resource.labels.service_name"]
      }
    }
  ]
}

# Cloud Run — Latency (DELTA/DISTRIBUTION → must use ALIGN_PERCENTILE_95)
module "cloud_run_high_latency_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Cloud Run High Request Latency"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "P95 Latency > 2 seconds"
      filter          = "resource.type=\"cloud_run_revision\" AND metric.type=\"run.googleapis.com/request_latencies\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 2000

      aggregations = {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_PERCENTILE_95"
        cross_series_reducer = "REDUCE_MEAN"
        group_by_fields      = ["resource.labels.service_name"]
      }
    }
  ]
}

# Database — CPU
module "database_high_cpu_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Database High CPU Utilization"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "CPU Utilization > 80%"
      filter          = "resource.type=\"cloudsql_database\" AND metric.type=\"cloudsql.googleapis.com/database/cpu/utilization\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.80

      aggregations = {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  ]
}

# Database — Memory
module "database_high_memory_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Database High Memory Utilization"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "Memory Utilization > 85%"
      filter          = "resource.type=\"cloudsql_database\" AND metric.type=\"cloudsql.googleapis.com/database/memory/utilization\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.85

      aggregations = {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  ]
}

# Database — Disk
module "database_high_disk_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Database High Disk Utilization"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "Disk Utilization > 80%"
      filter          = "resource.type=\"cloudsql_database\" AND metric.type=\"cloudsql.googleapis.com/database/disk/utilization\""
      duration        = "600s"
      comparison      = "COMPARISON_GT"
      threshold_value = 0.80

      aggregations = {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_MEAN"
      }
    }
  ]
}

# Database — Connection pool (correct metric type for PostgreSQL; swap for mysql_connections if MySQL)
# module "database_connection_pool_alert" {
#   source                = "../../../modules/observability/alerts"
#   display_name          = "Database Connection Pool Near Limit"
#   combiner              = "OR"
#   notification_channels = [google_monitoring_notification_channel.email_alerts.id]

#   conditions = [
#     {
#       display_name    = "Active Connections > 800"
#       filter          = "resource.type=\"cloudsql_database\" AND metric.type=\"cloudsql.googleapis.com/database/postgresql/num_backends\""
#       duration        = "300s"
#       comparison      = "COMPARISON_GT"
#       threshold_value = 800

#       aggregations = {
#         alignment_period   = "60s"
#         per_series_aligner = "ALIGN_MEAN"
#       }
#     }
#   ]
# }

# Database — Slow queries (alert on log-based metric created above)
module "database_slow_queries_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Database Slow Queries Detected"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "Slow Query Rate > 10/min"
      filter          = "metric.type=\"logging.googleapis.com/user/database_slow_queries\" AND resource.type=\"cloudsql_database\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 10

      aggregations = {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_RATE"
      }
    }
  ]
}

# LB — Latency (correct resource type is https_lb_rule, metric is DELTA/DISTRIBUTION)
module "lb_high_latency_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Load Balancer High Latency"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "P95 Latency > 3 seconds"
      filter          = "resource.type=\"https_lb_rule\" AND metric.type=\"loadbalancing.googleapis.com/https/total_latencies\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 3000

      aggregations = {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_PERCENTILE_95"
        cross_series_reducer = "REDUCE_MEAN"
        group_by_fields      = ["resource.labels.url_map_name"]
      }
    }
  ]
}

# LB — 4xx rate (alert on log-based metric)
module "http_4xx_rate_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "High 4xx Error Rate"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]
  conditions = [{
    display_name    = "4xx Error Rate > 50/min"
    filter          = "resource.type=\"https_lb_rule\" AND metric.type=\"loadbalancing.googleapis.com/https/request_count\" AND metric.label.response_code_class=\"400\""
    duration        = "300s"
    comparison      = "COMPARISON_GT"
    threshold_value = 50
    aggregations = {
      alignment_period     = "60s"
      per_series_aligner   = "ALIGN_DELTA"
      cross_series_reducer = "REDUCE_SUM"
      group_by_fields      = ["resource.labels.url_map_name"]
    }
  }]
}

# LB — 5xx / high error rate (alert on log-based metric)
module "high_error_rate_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "High Error Rate Alert"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]
  conditions = [{
    display_name    = "HTTP 5xx Error Rate > 10/min"
    filter          = "resource.type=\"https_lb_rule\" AND metric.type=\"loadbalancing.googleapis.com/https/request_count\" AND metric.label.response_code_class=\"500\""
    duration        = "300s"
    comparison      = "COMPARISON_GT"
    threshold_value = 10
    aggregations = {
      alignment_period     = "60s"
      per_series_aligner   = "ALIGN_DELTA"
      cross_series_reducer = "REDUCE_SUM"
      group_by_fields      = ["resource.labels.url_map_name"]
    }
  }]
}

# Cloud Armor — high block rate (alert on log-based metric)
# module "cloud_armor_high_block_rate_alert" {
#   source                = "../../../modules/observability/alerts"
#   display_name          = "Cloud Armor High Block Rate"
#   combiner              = "OR"
#   notification_channels = [google_monitoring_notification_channel.email_alerts.id]

#   conditions = [
#     {
#       display_name    = "Blocked Requests > 100/min"
#       filter          = "metric.type=\"logging.googleapis.com/user/cloud_armor_blocked_requests\" AND resource.type=\"http_load_balancer\""
#       duration        = "300s"
#       comparison      = "COMPARISON_GT"
#       threshold_value = 100

#       aggregations = {
#         alignment_period   = "60s"
#         per_series_aligner = "ALIGN_RATE"
#       }
#     }
#   ]
# }

# Database — connection errors (alert on log-based metric)
module "database_connection_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Database Connection Alert"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "Database Connection Errors > 5/min"
      filter          = "metric.type=\"logging.googleapis.com/user/database_connection_errors\" AND resource.type=\"cloudsql_database\""
      duration        = "300s"
      comparison      = "COMPARISON_GT"
      threshold_value = 5

      aggregations = {
        alignment_period   = "60s"
        per_series_aligner = "ALIGN_RATE"
      }
    }
  ]
}

# Cloud Function — error rate (alert on log-based metric)
module "function_error_rate_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Cloud Function High Error Rate"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]
  conditions = [{
    display_name    = "Function Error Rate > 5/min"
    filter          = "metric.type=\"logging.googleapis.com/user/function_errors\" AND resource.type=\"cloud_run_revision\""
    duration        = "300s"
    comparison      = "COMPARISON_GT"
    threshold_value = 5
    aggregations = {
      alignment_period     = "60s"
      per_series_aligner   = "ALIGN_RATE"
      cross_series_reducer = "REDUCE_SUM"
      group_by_fields      = ["resource.labels.service_name"]
    }
  }]
  depends_on = [module.function_errors]
}

# Cloud Function — execution time (DELTA/DISTRIBUTION → ALIGN_PERCENTILE_95)
module "function_execution_time_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Cloud Function High Execution Time"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [{
    display_name    = "P95 Function Latency > 30 seconds"
    filter          = "resource.type=\"cloud_run_revision\" AND resource.labels.service_name=\"carshub-media-function-${var.environment}\" AND metric.type=\"run.googleapis.com/request_latencies\""
    duration        = "300s"
    comparison      = "COMPARISON_GT"
    threshold_value = 30000
    aggregations = {
      alignment_period     = "60s"
      per_series_aligner   = "ALIGN_PERCENTILE_95"
      cross_series_reducer = "REDUCE_MEAN"
      group_by_fields      = ["resource.labels.service_name"]
    }
  }]
}

# Application error spike (alert on log-based metric)
module "application_error_spike_alert" {
  source                = "../../../modules/observability/alerts"
  display_name          = "Application Error Spike"
  combiner              = "OR"
  notification_channels = [google_monitoring_notification_channel.email_alerts.id]

  conditions = [
    {
      display_name    = "Error Rate Spike > 20/min"
      filter          = "metric.type=\"logging.googleapis.com/user/application_errors\" AND resource.type=\"cloud_run_revision\""
      duration        = "180s"
      comparison      = "COMPARISON_GT"
      threshold_value = 20

      aggregations = {
        alignment_period     = "60s"
        per_series_aligner   = "ALIGN_RATE"
        cross_series_reducer = "REDUCE_SUM"
        group_by_fields      = ["resource.labels.service_name"]
      }
    }
  ]
}

# -----------------------------------------------------------------------------------------
# AppHub Configuration
# -----------------------------------------------------------------------------------------
resource "google_apphub_application" "carshub_app_hub" {
  location       = var.location
  application_id = "carshub-app-hub"

  scope {
    type = "REGIONAL"
  }
}

data "google_apphub_discovered_service" "carshub_frontend" {
  location    = var.location
  service_uri = "//run.googleapis.com/${module.carshub_frontend_service.service_id}"
}

data "google_apphub_discovered_service" "carshub_backend" {
  location    = var.location
  service_uri = "//run.googleapis.com/${module.carshub_backend_service.service_id}"
}

data "google_apphub_discovered_service" "carshub_frontend_lb" {
  location    = "global"
  service_uri = "//compute.googleapis.com/${module.carshub_frontend_service_lb.global_http_forwarding_rule_id}"
}

data "google_apphub_discovered_service" "carshub_backend_lb" {
  location    = "global"
  service_uri = "//compute.googleapis.com/${module.carshub_backend_service_lb.global_http_forwarding_rule_id}"
}

data "google_apphub_discovered_service" "carshub_cdn_lb" {
  location    = "global"
  service_uri = "//compute.googleapis.com/${module.carshub_cdn.global_http_forwarding_rule_id}"
}

resource "google_apphub_service" "carshub_frontend_service" {
  location           = var.location
  application_id     = google_apphub_application.carshub_app_hub.application_id
  service_id         = "carshub-frontend-service"
  display_name       = "CarsHub Frontend Service"
  discovered_service = data.google_apphub_discovered_service.carshub_frontend.name
}

resource "google_apphub_service" "carshub_backend_service" {
  location           = var.location
  application_id     = google_apphub_application.carshub_app_hub.application_id
  service_id         = "carshub-backend-service"
  display_name       = "CarsHub Backend Service"
  discovered_service = data.google_apphub_discovered_service.carshub_backend.name
}

resource "google_apphub_service" "carshub_frontend_lb" {
  location           = "global"
  application_id     = google_apphub_application.carshub_app_hub.application_id
  service_id         = "carshub-frontend-lb"
  display_name       = "CarsHub Frontend Load Balancer"
  discovered_service = data.google_apphub_discovered_service.carshub_frontend_lb.name
}

resource "google_apphub_service" "carshub_backend_lb" {
  location           = "global"
  application_id     = google_apphub_application.carshub_app_hub.application_id
  service_id         = "carshub-backend-lb"
  display_name       = "CarsHub Backend Load Balancer"
  discovered_service = data.google_apphub_discovered_service.carshub_backend_lb.name
}

resource "google_apphub_service" "carshub_cdn_service" {
  location           = "global"
  application_id     = google_apphub_application.carshub_app_hub.application_id
  service_id         = "carshub-media-cdn-lb"
  display_name       = "CarsHub Media CDN Load Balancer"
  discovered_service = data.google_apphub_discovered_service.carshub_cdn_lb.name
}