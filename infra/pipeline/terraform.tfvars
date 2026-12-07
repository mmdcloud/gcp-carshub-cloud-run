location   = "us-east1"
project_id = "encoded-alpha-457108-e8"

# Match the target environment for Cloud Build triggers/SA (e.g., "dev", "staging", "prod")
environment = "dev"

# Per-stage Cloud Run target regions
dev_location     = "us-central1"
staging_location = "us-central1"
prod_location    = "us-east1"

# Leave empty to default to carshub-cloud-run-sa-<environment>@<project_id>.iam.gserviceaccount.com
cloud_run_sa_email = ""

# Optional: fill with deployed LB/CDN IPs once created to populate trigger substitutions
backend_lb_ip  = ""
cdn_lb_ip      = ""
frontend_lb_ip = ""
