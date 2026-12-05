variable "source_uri" {}
variable "source_ref" {}
variable "repo_type" {}
variable "filename" {}
variable "location" {}
variable "trigger_name" {}
variable "service_account" {}
variable "repo_name" {}
variable "substitutions" {
  type = map(string)
}
variable "included_files" {
  description = "Glob patterns of changed files that trigger this build."
  type        = list(string)
  default     = []
}