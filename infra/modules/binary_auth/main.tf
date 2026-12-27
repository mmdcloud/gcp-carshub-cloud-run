# Binary Authorization and Cloud KMS resources are commented out while Binary Authorization is disabled.
#
# locals {
#   binauthz_apis = toset([
#     "binaryauthorization.googleapis.com",
#     "cloudkms.googleapis.com",
#     "containeranalysis.googleapis.com",
#   ])
#   attesters = toset(var.attester_service_accounts)
# }
#
# resource "google_project_service" "binauthz_apis" {
#   for_each           = local.binauthz_apis
#   project            = var.project_id
#   service            = each.value
#   disable_on_destroy = false
# }
#
# resource "google_kms_key_ring" "binauthz" {
#   project    = var.project_id
#   name       = var.key_ring_name
#   location   = var.kms_location
#   depends_on = [google_project_service.binauthz_apis]
# }
#
# resource "google_kms_crypto_key" "attestor_key" {
#   name     = var.crypto_key_name
#   key_ring = google_kms_key_ring.binauthz.id
#   purpose  = "ASYMMETRIC_SIGN"
#
#   version_template {
#     algorithm        = "EC_SIGN_P256_SHA256"
#     protection_level = "SOFTWARE"
#   }
# }
#
# data "google_kms_crypto_key_version" "attestor_key_version" {
#   crypto_key = google_kms_crypto_key.attestor_key.id
# }
#
# resource "google_container_analysis_note" "attestor_note" {
#   project = var.project_id
#   name    = var.note_id
#
#   attestation_authority {
#     hint {
#       human_readable_name = var.note_display_name
#     }
#   }
#
#   depends_on = [google_project_service.binauthz_apis]
# }
#
# resource "google_binary_authorization_attestor" "attestor" {
#   project = var.project_id
#   name    = var.attestor_name
#
#   attestation_authority_note {
#     note_reference = google_container_analysis_note.attestor_note.name
#
#     public_keys {
#       id = data.google_kms_crypto_key_version.attestor_key_version.id
#
#       pkix_public_key {
#         public_key_pem      = data.google_kms_crypto_key_version.attestor_key_version.public_key[0].pem
#         signature_algorithm = data.google_kms_crypto_key_version.attestor_key_version.public_key[0].algorithm
#       }
#     }
#   }
# }
#
# # IAM for Cloud Build / CI service accounts to sign digests and attach attestations
# resource "google_kms_crypto_key_iam_member" "attester_signer" {
#   for_each      = local.attesters
#   crypto_key_id = google_kms_crypto_key.attestor_key.id
#   role          = "roles/cloudkms.signerVerifier"
#   member        = "serviceAccount:${each.value}"
# }
#
# resource "google_kms_crypto_key_iam_member" "attester_viewer" {
#   for_each      = local.attesters
#   crypto_key_id = google_kms_crypto_key.attestor_key.id
#   role          = "roles/cloudkms.viewer"
#   member        = "serviceAccount:${each.value}"
# }
#
# resource "google_container_analysis_note_iam_member" "note_attacher" {
#   for_each = local.attesters
#   project  = var.project_id
#   note     = google_container_analysis_note.attestor_note.name
#   role     = "roles/containeranalysis.notes.attacher"
#   member   = "serviceAccount:${each.value}"
# }
#
# resource "google_binary_authorization_attestor_iam_member" "attestor_verifier" {
#   for_each = local.attesters
#   project  = var.project_id
#   attestor = google_binary_authorization_attestor.attestor.name
#   role     = "roles/binaryauthorization.attestorsVerifier"
#   member   = "serviceAccount:${each.value}"
# }
#
# resource "google_binary_authorization_policy" "policy" {
#   count                         = var.manage_project_policy ? 1 : 0
#   project                       = var.project_id
#   global_policy_evaluation_mode = "ENABLE"
#
#   dynamic "admission_whitelist_patterns" {
#     for_each = var.admission_whitelist_patterns
#     content {
#       name_pattern = admission_whitelist_patterns.value
#     }
#   }
#
#   default_admission_rule {
#     evaluation_mode         = "REQUIRE_ATTESTATION"
#     enforcement_mode        = var.enforcement_mode
#     require_attestations_by = [google_binary_authorization_attestor.attestor.name]
#   }
#
#   depends_on = [google_project_service.binauthz_apis]
# }
