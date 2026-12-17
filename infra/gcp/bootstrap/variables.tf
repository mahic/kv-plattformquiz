variable "project_id" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{4,28}[a-z0-9]$", var.project_id))
    error_message = "Set GCP_PROJECT_ID to an existing Google Cloud project ID."
  }
}

variable "region" {
  type    = string
  default = "europe-west1"
}

variable "github_repository" {
  type = string
  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.github_repository))
    error_message = "Use owner/repository for GITHUB_REPOSITORY."
  }
}

variable "environment" {
  type = string
  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "Set GCP_ENVIRONMENT to staging or production."
  }
}
