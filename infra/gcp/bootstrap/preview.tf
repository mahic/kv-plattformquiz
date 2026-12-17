module "preview" {
  count       = var.environment == "staging" ? 1 : 0
  source      = "../modules/manual_identity"
  project_id  = var.project_id
  repository  = var.github_repository
  environment = "preview-staging"
  workflow    = "terraform-plan.yml"
  account_id  = "quiz-preview"
  depends_on  = [google_project_service.api]
}

resource "google_project_iam_member" "preview" {
  for_each = var.environment == "staging" ? toset([
    "roles/cloudsql.viewer",
    "roles/run.viewer",
    "roles/secretmanager.viewer",
    "roles/serviceusage.serviceUsageConsumer",
  ]) : toset([])
  project = var.project_id
  role    = each.key
  member  = module.preview[0].member
}

resource "google_storage_bucket_iam_member" "preview" {
  count  = length(module.preview)
  bucket = google_storage_bucket.state.name
  role   = "roles/storage.objectViewer"
  member = module.preview[0].member
}

output "preview_variables" {
  value = var.environment == "staging" ? merge(module.preview[0].github_variables, {
    GCP_REGION                  = var.region
    GCP_RUNTIME_SERVICE_ACCOUNT = google_service_account.runtime.email
    TF_STATE_BUCKET             = google_storage_bucket.state.name
  }) : null
}
