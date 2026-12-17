mock_provider "google" {}

variables {
  project_id        = "quiz-test"
  github_repository = "example/quiz"
  environment       = "production"
  region            = "europe-west1"
}

run "isolated_state" {
  command = plan
  assert {
    condition = (
      output.bootstrap_variables.BOOTSTRAP_STATE_BUCKET == "quiz-test-bootstrap-state" &&
      google_storage_bucket.bootstrap.public_access_prevention == "enforced" &&
      google_storage_bucket.bootstrap.versioning[0].enabled &&
      google_storage_bucket.bootstrap.uniform_bucket_level_access
    )
    error_message = "Bootstrap requires private versioned storage separate from the application."
  }
}
