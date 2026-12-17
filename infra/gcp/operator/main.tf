terraform {
  required_version = ">= 1.11, < 2"
  backend "local" {}
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
  }
}

variable "project_id" {
  type = string
}
variable "region" {
  type = string
}
variable "github_repository" {
  type = string
}
variable "environment" {
  type = string
  validation {
    condition     = contains(["staging", "production"], var.environment)
    error_message = "Choose staging or production."
  }
}

provider "google" {
  project = var.project_id
}

module "bootstrap" {
  source      = "../modules/manual_identity"
  project_id  = var.project_id
  repository  = var.github_repository
  environment = "bootstrap-${var.environment}"
  workflow    = "bootstrap.yml"
  account_id  = "quiz-bootstrap"
}

resource "google_storage_bucket" "bootstrap" {
  name                        = "${var.project_id}-bootstrap-state"
  location                    = var.region
  uniform_bucket_level_access = true
  public_access_prevention    = "enforced"
  versioning {
    enabled = true
  }
  lifecycle {
    prevent_destroy = true
  }
}

resource "google_project_iam_member" "bootstrap" {
  for_each = toset([
    "roles/serviceusage.serviceUsageAdmin",
    "roles/resourcemanager.projectIamAdmin",
    "roles/iam.serviceAccountAdmin",
    "roles/iam.workloadIdentityPoolAdmin",
    "roles/storage.admin",
    "roles/artifactregistry.admin",
    "roles/firebase.admin",
  ])
  project = var.project_id
  role    = each.key
  member  = module.bootstrap.member
}

output "bootstrap_variables" {
  value = merge(module.bootstrap.github_variables, {
    GCP_REGION             = var.region
    BOOTSTRAP_STATE_BUCKET = google_storage_bucket.bootstrap.name
  })
}
