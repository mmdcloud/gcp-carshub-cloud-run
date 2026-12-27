location   = "us-central1"
project_id = "encoded-alpha-457108-e8"

# Match the dev environment for Cloud Build triggers/SA
environment = "dev"

# Per-stage Cloud Run target regions
dev_location  = "us-central1"
prod_location = "us-central1"

# Leave empty to default to carshub-cloud-run-sa-<environment>@<project_id>.iam.gserviceaccount.com
cloud_run_sa_email = ""

# Optional: fill with deployed LB/CDN/DB IPs (otherwise Cloud Build reads existing Cloud Run service env vars)
backend_lb_ip      = ""
prod_backend_lb_ip = ""
cdn_lb_ip          = ""
prod_cdn_lb_ip     = ""
frontend_lb_ip     = ""
dev_db_ip          = ""
prod_db_ip         = ""

enable_prod_verify = false

# Optional: Cloud Run function source bucket and runtime SAs (empty uses environment defaults)
function_source_bucket = ""
function_dev_sa_email  = ""
function_prod_sa_email = ""

# Binary Authorization policy enforcement mode (ENFORCED_BLOCK_AND_AUDIT_LOG or DRYRUN_AUDIT_LOG_ONLY)
# binauthz_kms_location     = "global"
# manage_binauthz_policy    = true
# binauthz_enforcement_mode = "ENFORCED_BLOCK_AND_AUDIT_LOG"
