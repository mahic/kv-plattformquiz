variable "project_id" {
  type = string
}
variable "repository" {
  type = string
  validation {
    condition     = can(regex("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$", var.repository))
    error_message = "Use owner/repository for the GitHub repository."
  }
}
variable "environment" {
  type = string
}
variable "workflow" {
  type = string
}
variable "account_id" {
  type = string
}

resource "google_service_account" "account" {
  project    = var.project_id
  account_id = var.account_id
}

# Separate pools prevent identities from another provider matching this binding.
resource "google_iam_workload_identity_pool" "pool" {
  project                   = var.project_id
  workload_identity_pool_id = var.account_id
}

resource "google_iam_workload_identity_pool_provider" "github" {
  project                            = var.project_id
  workload_identity_pool_id          = google_iam_workload_identity_pool.pool.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-actions"
  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
  }
  attribute_condition = join(" && ", [
    "assertion.repository == '${var.repository}'",
    "assertion.environment == '${var.environment}'",
    "assertion.event_name == 'workflow_dispatch'",
    "assertion.ref == 'refs/heads/main'",
    "assertion.workflow_ref == '${var.repository}/.github/workflows/${var.workflow}@refs/heads/main'",
  ])
}

resource "google_service_account_iam_member" "github" {
  service_account_id = google_service_account.account.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.pool.name}/attribute.repository/${var.repository}"
}

output "member" {
  value = google_service_account.account.member
}

output "github_variables" {
  value = {
    GCP_PROJECT_ID                 = var.project_id
    GCP_SERVICE_ACCOUNT            = google_service_account.account.email
    GCP_WORKLOAD_IDENTITY_PROVIDER = google_iam_workload_identity_pool_provider.github.name
  }
}
