# Deploying to GCP

[Deploy to GCP](../.github/workflows/deploy.yml) calls [CI](../.github/workflows/ci.yml)
at the selected revision. The deploy, bootstrap and live preview jobs use
separate Google identities. GitHub enforces approvals through environments.

## Workflow access

Only the [owners of `.github/`](../.github/CODEOWNERS) (`mahic` and
`kristeine`) may run these jobs, including CI. GitHub can still create a
workflow run for other users, but jobs are skipped. Both the original actor
and the rerun requester must be owners. An owner rerunning a non-owner's
run does not enable it. Skipped checks are not evidence of a successful build.

GitHub requires PRs on `main` and a fresh code-owner review for changes under
`.github/`, including the ownership rule itself. Update all job conditions
together with the owner list. Keep repository write access limited to owners:
CODEOWNERS does not control workflow execution on other branches. External
fork workflow runs require manual approval; never approve a modified workflow
that removes these restrictions. Environment approval is a separate gate.

| Event | Result |
| --- | --- |
| Open or update a PR | CI, including Terraform validation and mock plans |
| Manual `verify` (default) | CI only; no GCP access |
| Manual `staging` on `main` | Build, test and deploy without a second approval |
| Push to `main` matching a merged PR | Build, test and request production approval |
| Manual `GCP bootstrap` on `main` | Request approval to plan or apply foundation changes |
| Manual `Trusted PR Terraform preview` on `main` | Request a staging-only preview of a specific PR revision |
| PR closed without merging or direct push | No deployment |

Production runs on the `main` push, not a PR merge ref. The workflow checks
that the pushed SHA is the merge commit of a PR targeting `main`. Keep the
environment restricted to `main`. If upgrading from the `pull_request`
trigger, plan and apply the production bootstrap to update the Google OIDC
event condition to `push` before approving the new production deployment.

The two release paths package the tested backend image and static frontend
from the same run. The deploy job pushes the image to Artifact Registry,
plans and applies [application Terraform](../infra/gcp/application/) with the image digest, then
publishes the static files to Firebase Hosting. Terraform owns Cloud Run,
PostgreSQL, the application database and user, and its Secret Manager password.
Deployments serialize per environment. A superseded production revision fails
the preflight check rather than replacing a newer release.

## Independent approval

All five [GitHub environments](https://github.com/mahic/kv-plattformquiz/settings/environments)
allow only the `main` branch. `production`, `bootstrap-production`,
`bootstrap-staging` and `preview-staging` require one approval from `mahic`
or `kristeine`. Self-review and administrator bypass are disabled for these
four environments. Only manual `staging` deploys without another reviewer.

In **Actions**, open the waiting run, check the job's revision, target and
operation, then select **Review deployments** and approve or reject it.
GitHub holds the protected job before it can request cloud credentials.
These rules live in repository settings, not YAML. Verify them before
changing visibility or recreating an environment. Actions logs are public;
do not print sensitive data or upload saved Terraform plans.

## Application prerequisites

Missing build inputs fail packaging before authentication. See the
[CI checks](software-factory.md#checks-and-definition-of-done) and these application contracts:

- `src/backend/Dockerfile` builds from `src/backend/`. Listen on `0.0.0.0`
  using Cloud Run's `PORT` (default 8080). Use PostgreSQL variables `PGHOST`
  (Cloud SQL Unix socket directory), `PGDATABASE`, `PGUSER` and `PGPASSWORD`.
  At startup the backend runs Alembic migrations to `head` before serving
  requests. A PostgreSQL transaction-level advisory lock serializes migrations
  across instances. The database user must be able to apply schema changes.
  Connection or migration failure prevents startup. No separate migration
  job is needed.
- `bun run build` in `src/frontend/` must emit `dist/index.html` and static
  assets. Use relative `/api/` requests. [Firebase Hosting](../firebase.json)
  forwards the original path to `quiz-api` and serves the SPA for other routes.
  Both Hosting and Cloud Run are public, including the direct Cloud Run URL.
  Enforce access to protected data in the application before releasing.

## One-time setup per environment

Use **separate projects** for `staging` and `production`. Both incur costs,
including a continuously running, deletion-protected Cloud SQL instance.

Start with an existing dedicated GCP project with billing. Have an administrator
enable Service Usage, Cloud Resource Manager, IAM, IAM Service Account Credentials,
Security Token Service and Cloud Storage APIs. Accept Firebase terms in the
Firebase console if required. Do not use the deployer to administer its own IAM.

From the repository root:

```sh
gcloud auth application-default login
test -f .env.staging || cp .env.example .env.staging
test -f .env.production || cp .env.example .env.production
```

Configure each Git-ignored file with the matching project and environment:

| File | `GCP_PROJECT_ID` | `GCP_ENVIRONMENT` |
| --- | --- | --- |
| `.env.staging` | `kv-plattformquiz-staging` | `staging` |
| `.env.production` | `kv-plattformquiz` | `production` |

Pass `ENV=staging` or `ENV=production` to every project-specific Make target.
Make reads only the selected file. With neither named file present, omitting
`ENV` still supports the legacy `.env`. `make terraform-test` needs no project.
Do not run different environments concurrently in one checkout because Terraform
shares backend initialization metadata. Leave `GITHUB_REPOSITORY=mahic/kv-plattformquiz` unless using
a fork. Choose a region supported by Firebase Hosting's Cloud Run integration
before creating resources; the default is `europe-west1`. Use unquoted
`KEY=value` lines.

```sh
make operator-plan ENV=staging
make operator-apply ENV=staging
make operator-outputs ENV=staging
```

The [operator root](../infra/gcp/operator/) is never applied by Actions.
It needs permission to manage project IAM, service accounts, federation and
storage. It creates a private, versioned `PROJECT_ID-bootstrap-state` bucket
and `quiz-bootstrap` with its own GitHub federation pool. This account can
administer project IAM; treat it as highly privileged. The operator's own
`infra/gcp/operator/PROJECT_ID.tfstate` is local and Git-ignored. Back it up
securely, restore it before changing checkout and use one operator at a time.

Have an administrator grant your Google user **Service Account Token Creator**
on `quiz-bootstrap@PROJECT_ID.iam.gserviceaccount.com` only, then run:

```sh
make bootstrap-login ENV=staging    # replaces local ADC with impersonated ADC
make bootstrap-init ENV=staging     # see migration below for old state
make bootstrap-plan ENV=staging
make bootstrap-apply ENV=staging
make bootstrap-outputs ENV=staging
gcloud auth application-default login  # return to your regular identity
```

The plan and apply targets both run initialization. [Bootstrap](../infra/gcp/bootstrap/)
enables APIs, creates the private versioned `PROJECT_ID-terraform-state` bucket,
the `quiz` Docker repository, Firebase project and default Hosting site,
`quiz-runtime` and `quiz-deploy` service accounts, IAM grants and GitHub OIDC
federation. Adding Firebase to a project is irreversible. If resources already
exist, import them into the correct state before applying. The runtime has
Cloud SQL Client; application Terraform grants access to the password secret.
The deployer has project-level administration of Cloud SQL, Cloud Run,
Secret Manager and Firebase Hosting. Keep unrelated workloads out of this project.

Copy each output map to **Settings > Environments > Environment variables**:

| Output | GitHub environment |
| --- | --- |
| `bootstrap_variables` from `make operator-outputs` | `bootstrap-staging` or `bootstrap-production` |
| `github_variables` from `make bootstrap-outputs` | `staging` or `production` |
| `preview_variables` from staging `make bootstrap-outputs` | `preview-staging` |

Use the matching project for each environment. Do not store service account
keys. Federation checks repository, workflow, environment, branch and event.
Repeat with `ENV=production`. If the production project previously trusted
`bootstrap-staging`, review `make operator-plan ENV=production` for the change
to `bootstrap-production` before applying. Editing a local file does not change
Google federation or GitHub variables.
The deployer only receives access to application state at `quiz/PROJECT_ID`.

### Migrating existing local bootstrap state

Skip this for new projects. Before running the new `make bootstrap-init`,
back up `infra/gcp/bootstrap/PROJECT_ID.tfstate` and verify the remote prefix
is empty. Complete the operator steps above. In the checkout last initialized
with the old local backend for that project, run `make bootstrap-migrate`.
It checks the cached local path and invokes interactive `terraform init
-migrate-state`. If the cache is missing, initialize the previous version's
local backend for this project before upgrading. Confirm `terraform
-chdir=infra/gcp/bootstrap state list` matches the previous inventory, then
archive the old local state outside the repository. Run `make bootstrap-plan`
and investigate any unexpected replacements before applying.

## Subsequent infrastructure changes

Run [GCP bootstrap](../.github/workflows/bootstrap.yml) from `main` with
`plan` first. Review its output. Dispatch `apply` separately for the same
revision and target. Each requires independent approval. Apply generates a
fresh plan and applies that saved plan in the same job, not a previous run's
artifact. Only use this workflow after local initialization and state migration.

For PRs, CI prints **mock** resource plans, not diffs against live state.
After a first staging deployment, the PR author must dispatch
[Trusted PR Terraform preview](../.github/workflows/terraform-plan.yml)
on `main` with the open PR number so that self-review protection excludes
the author. Only same-repository PRs targeting `main` qualify.
The reviewer must inspect the exact SHA in the preview job name,
including Terraform providers, lockfiles and modules. Terraform can execute
code during planning; never approve untrusted changes. The workflow rechecks
the SHA and uses `quiz-preview` with read-only staging access and the current
deployed image. It runs without a state lock, cannot apply, and does not
request database password contents. The write-only password is simulated;
never apply a preview plan. Concurrent changes can invalidate the result.

Protect `main` with PR review and required CI checks, including `terraform`.
Review changes to workflows and Terraform before merging. The deploy job
automatically applies its saved plan; a failed frontend publish does not undo
an already deployed backend. For rollback, merge a reviewed revert; database
changes require separate recovery planning.

## Local Terraform plan

After bootstrap, authenticate as above. `make init` derives the bucket and
runtime account from the project ID. For `make plan`, supply a published
backend digest (GitHub Actions supplies this automatically during a release):

```sh
make plan ENV=staging TF_VAR_image=europe-west1-docker.pkg.dev/PROJECT_ID/quiz/backend@sha256:DIGEST
```

Alternatively set `TF_VAR_image` in the selected environment file. `make` and `make plan` both
initialize the GCS backend and show the plan without applying it. For an
existing setup, replace `TF_VAR_project_id` with `GCP_PROJECT_ID` in `.env`;
keep any nonstandard `TF_STATE_BUCKET` and `TF_VAR_runtime_service_account`
overrides to avoid pointing at different infrastructure.

## Testing

From the repository root, without GCP credentials, in a fresh checkout:

```sh
go run github.com/rhysd/actionlint/cmd/actionlint@v1.7.9 .github/workflows/*.yml
make terraform-test
act workflow_dispatch -W .github/workflows/deploy.yml --input target=verify -n
```

Use Terraform 1.17.0 to match CI. The tests mock Google and verify the
bootstrap IAM conditions, bucket settings, deployment region and rejection
of mutable image tags. `act -n` simulates job
selection only; it does not execute the builds or verify Google permissions.

Once the workflow exists on the default branch, choose **Actions > Deploy to
GCP > Run workflow**. Select `main` and `verify` first. Check that
`deploy` is skipped. There is no manual production option.

### Staging verification (operator only)

After setup, an authorized operator can select `staging` on `main` to
exercise the real release path. After deployment, open the staging Hosting
site and check for **Healthy**. Verify both routes through Hosting using
the staging project ID:

```sh
STAGING_URL=https://kv-plattformquiz-staging.web.app
curl -i "$STAGING_URL/api/health"
curl -i "$STAGING_URL/api/ping"
```

Expect HTTP 200 with `{"status":"ok"}` for health (PostgreSQL `SELECT 1`)
and `"pong"` for ping (a read from `quizzes`, even if empty). A database
query failure returns HTTP 503 with `{"detail":"Database unavailable"}`.
If only ping fails, check that the migrated `quizzes` table is readable.
