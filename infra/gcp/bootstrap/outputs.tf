output "github_variables" {
  description = "GitHub Actions environment variables for this project."
  value = {
    GCP_PROJECT_ID                 = var.project_id
    GCP_REGION                     = var.region
    GCP_RUNTIME_SERVICE_ACCOUNT    = google_service_account.runtime.email
    GCP_DEPLOY_SERVICE_ACCOUNT     = google_service_account.deploy.email
    GCP_WORKLOAD_IDENTITY_PROVIDER = google_iam_workload_identity_pool_provider.github.name
    TF_STATE_BUCKET                = google_storage_bucket.state.name
  }
}
