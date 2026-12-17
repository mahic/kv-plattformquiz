terraform {
  required_version = ">= 1.11, < 2"
  backend "gcs" {}
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 7.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }
}

variable "project_id" {
  type = string
}

variable "image" {
  type = string
  validation {
    condition     = can(regex("@sha256:[0-9a-f]{64}$", var.image))
    error_message = "Deploy an immutable backend image digest."
  }
}

variable "runtime_service_account" {
  type = string
}

variable "preview" {
  type        = bool
  default     = false
  description = "Read-only plan without access to database credentials. Never apply."
}

variable "region" {
  type    = string
  default = "europe-west1"
}

provider "google" {
  project = var.project_id
  region  = var.region
}

resource "google_sql_database_instance" "postgres" {
  name                = "quiz-postgres"
  region              = var.region
  database_version    = "POSTGRES_16"
  deletion_protection = true
  settings {
    edition                     = "ENTERPRISE"
    tier                        = "db-custom-1-3840"
    deletion_protection_enabled = true
    connector_enforcement       = "REQUIRED"
    backup_configuration {
      enabled                        = true
      point_in_time_recovery_enabled = true
    }
  }
}

resource "google_sql_database" "quiz" {
  name     = "quiz"
  instance = google_sql_database_instance.postgres.name
}

ephemeral "random_password" "database" {
  length  = 32
  special = false
}

resource "google_sql_user" "quiz" {
  name     = "quiz"
  instance = google_sql_database_instance.postgres.name
  # The provider requires both write-only fields even in a speculative plan.
  password_wo         = var.preview ? ephemeral.random_password.database.result : ephemeral.google_secret_manager_secret_version.database[0].secret_data
  password_wo_version = google_secret_manager_secret_version.password.version
}

resource "google_secret_manager_secret" "password" {
  secret_id = "quiz-db-password"
  replication {
    auto {}
  }
}

resource "google_secret_manager_secret_version" "password" {
  secret                 = google_secret_manager_secret.password.id
  secret_data_wo         = ephemeral.random_password.database.result
  secret_data_wo_version = 1
}

# Use the persisted version even when retrying a partially completed apply.
ephemeral "google_secret_manager_secret_version" "database" {
  count   = var.preview ? 0 : 1
  project = var.project_id
  secret  = google_secret_manager_secret.password.secret_id
  version = google_secret_manager_secret_version.password.version
}

resource "google_secret_manager_secret_iam_member" "runtime" {
  secret_id = google_secret_manager_secret.password.id
  role      = "roles/secretmanager.secretAccessor"
  member    = "serviceAccount:${var.runtime_service_account}"
}

resource "google_cloud_run_v2_service" "backend" {
  name                 = "quiz-api"
  location             = var.region
  invoker_iam_disabled = true

  template {
    service_account = var.runtime_service_account
    scaling {
      max_instance_count = 5
    }
    volumes {
      name = "cloudsql"
      cloud_sql_instance {
        instances = [google_sql_database_instance.postgres.connection_name]
      }
    }
    containers {
      image = var.image
      volume_mounts {
        name       = "cloudsql"
        mount_path = "/cloudsql"
      }
      env {
        name  = "PGHOST"
        value = "/cloudsql/${google_sql_database_instance.postgres.connection_name}"
      }
      env {
        name  = "PGDATABASE"
        value = google_sql_database.quiz.name
      }
      env {
        name  = "PGUSER"
        value = google_sql_user.quiz.name
      }
      env {
        name = "PGPASSWORD"
        value_source {
          secret_key_ref {
            secret  = google_secret_manager_secret.password.secret_id
            version = google_secret_manager_secret_version.password.version
          }
        }
      }
    }
  }
  depends_on = [google_secret_manager_secret_iam_member.runtime]
}
