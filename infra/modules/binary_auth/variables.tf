variable "project_id" {
  description = "GCP project ID."
  type        = string
}

variable "kms_location" {
  description = "GCP location for the Binary Authorization KMS key ring."
  type        = string
  default     = "global"
}

variable "key_ring_name" {
  description = "Name of the KMS key ring for Binary Authorization signing keys."
  type        = string
}

variable "crypto_key_name" {
  description = "Name of the asymmetric signing KMS crypto key."
  type        = string
}

variable "note_id" {
  description = "Container Analysis attestation note ID."
  type        = string
}

variable "note_display_name" {
  description = "Human-readable name stored on the Container Analysis note."
  type        = string
  default     = "CarsHub CI/CD Attestation Authority"
}

variable "attestor_name" {
  description = "Name of the Binary Authorization attestor."
  type        = string
}

variable "attester_service_accounts" {
  description = "Service account emails permitted to sign and create attestations (e.g. Cloud Build SA)."
  type        = list(string)
  default     = []
}

variable "manage_project_policy" {
  description = "Whether this module manages the project-wide google_binary_authorization_policy."
  type        = bool
  default     = true
}

variable "enforcement_mode" {
  description = "Binary Authorization default admission rule enforcement mode."
  type        = string
  default     = "ENFORCED_BLOCK_AND_AUDIT_LOG"

  validation {
    condition     = contains(["ENFORCED_BLOCK_AND_AUDIT_LOG", "DRYRUN_AUDIT_LOG_ONLY"], var.enforcement_mode)
    error_message = "enforcement_mode must be ENFORCED_BLOCK_AND_AUDIT_LOG or DRYRUN_AUDIT_LOG_ONLY."
  }
}

variable "admission_whitelist_patterns" {
  description = "Image name patterns exempt from attestation checks (trailing * or ** only)."
  type        = list(string)
  default     = []
}
