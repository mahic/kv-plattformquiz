resource "google_service_account" "runtime" {
  account_id = "quiz-runtime"
  depends_on = [google_project_service.api]
}

resource "google_service_account" "deploy" {
  account_id = "quiz-deploy"
  depends_on = [google_project_service.api]
}

resource "google_project_iam_member" "runtime_sql" {
  project = var.project_id
  role    = "roles/cloudsql.client"
  member  = google_service_account.runtime.member
}

resource "google_project_iam_member" "deploy" {
  for_each = toset([
    "roles/cloudsql.admin",
    "roles/firebasehosting.admin",
    "roles/run.admin",
    "roles/secretmanager.admin",
    "roles/serviceusage.serviceUsageConsumer",
  ])
  project = var.project_id
  role    = each.key
  member  = google_service_account.deploy.member
}

resource "google_service_account_iam_member" "act_as_runtime" {
  service_account_id = google_service_account.runtime.name
  role               = "roles/iam.serviceAccountUser"
  member             = google_service_account.deploy.member
}

resource "google_storage_bucket_iam_member" "deploy" {
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectAdmin"
  member = google_service_account.deploy.member
}

resource "google_artifact_registry_repository_iam_member" "deploy" {
  location   = google_artifact_registry_repository.quiz.location
  repository = google_artifact_registry_repository.quiz.repository_id
  role       = "roles/artifactregistry.writer"
  member     = google_service_account.deploy.member
}

resource "google_iam_workload_identity_pool" "github" {
  workload_identity_pool_id = "quiz-github"
  depends_on                = [google_project_service.api]
}

locals {
  event = var.environment == "production" ? "pull_request" : "workflow_dispatch"
}

resource "google_iam_workload_identity_pool_provider" "github" {
  workload_identity_pool_id          = google_iam_workload_identity_pool.github.workload_identity_pool_id
  workload_identity_pool_provider_id = "github-actions"
  oidc {
    issuer_uri = "https://token.actions.githubusercontent.com"
  }
  attribute_mapping = {
    "google.subject"       = "assertion.sub"
    "attribute.repository" = "assertion.repository"
  }
  attribute_condition = join(" && ", [
    "assertion.repository == '${var.github_repository}'",
    "assertion.environment == '${var.environment}'",
    "assertion.event_name == '${local.event}'",
    "assertion.ref == 'refs/heads/main'",
    "assertion.workflow_ref == '${var.github_repository}/.github/workflows/deploy.yml@refs/heads/main'",
  ])
}

resource "google_service_account_iam_member" "github" {
  service_account_id = google_service_account.deploy.name
  role               = "roles/iam.workloadIdentityUser"
  member             = "principalSet://iam.googleapis.com/${google_iam_workload_identity_pool.github.name}/attribute.repository/${var.github_repository}"
}
