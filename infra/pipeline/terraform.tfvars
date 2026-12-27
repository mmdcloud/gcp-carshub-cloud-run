location   = "us-central1"
project_id = "encoded-alpha-457108-e8"

# Match the dev environment for Cloud Build triggers/SA
environment = "dev"

# Per-stage Cloud Run target regions
dev_location  = "us-central1"
prod_location = "us-central1"

# Leave empty to default to carshub-cloud-run-sa-<environment>@<project_id>.iam.gserviceaccount.com
cloud_run_sa_email = ""

# Deployed LB/CDN/DB IPs from dev/us-central1 and production/us-central1
backend_lb_ip      = "136.82.116.115"
prod_backend_lb_ip = "34.117.229.178"
cdn_lb_ip          = "136.69.110.203"
prod_cdn_lb_ip     = "35.241.42.190"
frontend_lb_ip     = "34.149.155.127"
dev_db_ip          = "10.239.0.3"
prod_db_ip         = "10.15.0.3"

enable_prod_verify = false

# Optional: Cloud Run function source bucket and runtime SAs (empty uses environment defaults)
function_source_bucket = ""
function_dev_sa_email  = ""
function_prod_sa_email = ""

# Binary Authorization policy enforcement mode (ENFORCED_BLOCK_AND_AUDIT_LOG or DRYRUN_AUDIT_LOG_ONLY)
# binauthz_kms_location     = "global"
# manage_binauthz_policy    = true
# binauthz_enforcement_mode = "ENFORCED_BLOCK_AND_AUDIT_LOG"
