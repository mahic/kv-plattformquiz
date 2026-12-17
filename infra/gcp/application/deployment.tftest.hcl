mock_provider "google" {}

variables {
  project_id              = "quiz-test"
  region                  = "europe-west4"
  runtime_service_account = "runtime@quiz-test.iam.gserviceaccount.com"
  image                   = "europe-west1-docker.pkg.dev/quiz-test/quiz/backend@sha256:${sha256("test")}"
}

run "deployment" {
  command = plan
  assert {
    condition = (
      google_cloud_run_v2_service.backend.location == var.region &&
      google_sql_database_instance.postgres.region == var.region &&
      google_cloud_run_v2_service.backend.template[0].containers[0].image == var.image &&
      google_cloud_run_v2_service.backend.template[0].service_account == var.runtime_service_account &&
      google_sql_database_instance.postgres.settings[0].connector_enforcement == "REQUIRED" &&
      google_sql_database_instance.postgres.settings[0].backup_configuration[0].point_in_time_recovery_enabled
    )
    error_message = "Expected the built image and runtime identity with connector-only, recoverable PostgreSQL."
  }
}

run "read_only_preview" {
  command = plan
  variables {
    preview = true
  }
  assert {
    condition     = length(ephemeral.google_secret_manager_secret_version.database) == 0
    error_message = "PR previews must not request the database password."
  }
}

run "reject_mutable_tag" {
  command = plan
  variables {
    image = "europe-west1-docker.pkg.dev/quiz-test/quiz/backend:latest"
  }
  expect_failures = [var.image]
}
