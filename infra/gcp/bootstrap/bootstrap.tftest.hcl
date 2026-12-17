mock_provider "google" {}
mock_provider "google-beta" {}

variables {
  project_id        = "quiz-test"
  environment       = "staging"
  github_repository = "example/quiz"
}

run "staging" {
  command = plan
  assert {
    condition = (
      length(module.preview) == 1 &&
      google_storage_bucket_iam_member.preview[0].role == "roles/storage.objectViewer" &&
      google_storage_bucket_iam_member.preview[0].bucket == google_storage_bucket.state.name
    )
    error_message = "Staging previews need read-only access to application state."
  }
  assert {
    condition = (
      google_storage_bucket.state.name == "quiz-test-terraform-state" &&
      google_storage_bucket.state.public_access_prevention == "enforced" &&
      google_storage_bucket.state.versioning[0].enabled &&
      google_storage_bucket.state.uniform_bucket_level_access
    )
    error_message = "Application state must be private, versioned and project-specific."
  }
  assert {
    condition = (
      strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.environment == 'staging'") &&
      strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.event_name == 'workflow_dispatch'")
    )
    error_message = "Staging requires a manual dispatch to the staging environment."
  }
}

run "production" {
  command = plan
  variables {
    environment = "production"
  }
  assert {
    condition     = length(module.preview) == 0 && length(google_project_iam_member.preview) == 0
    error_message = "No PR preview access in production."
  }
  assert {
    condition = (
      strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.environment == 'production'") &&
      strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.event_name == 'push'") &&
      strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.ref == 'refs/heads/main'") &&
      strcontains(google_iam_workload_identity_pool_provider.github.attribute_condition, "assertion.workflow_ref == 'example/quiz/.github/workflows/deploy.yml@refs/heads/main'")
    )
    error_message = "Production requires the deployment workflow on a push to main."
  }
}

run "invalid_environment" {
  command = plan
  variables {
    environment = "prod"
  }
  expect_failures = [var.environment]
}
