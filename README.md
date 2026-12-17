# kv-plattformquiz

## Repository layout

- [src/backend/](src/backend/) — Python and FastAPI backend, including integration tests.
- [src/frontend/](src/frontend/) — React frontend, including Bun unit tests.

See [AGENTS.md](AGENTS.md) for repository-wide technology requirements.

## Manual software factory

In a new VS Code Copilot chat, select `factory-orchestrator` and ask:
`Plan only: fetch the next eligible QUIZ ticket.` You can also paste a ticket
without Jira access. See the [operator guide](docs/software-factory.md#read-only-jira-intake)
for setup and eligibility rules.

Workflow diagrams: [Local execution](docs/software-factory.md#local-execution) |
[Proposed automation](docs/software-factory.md#proposed-automation) |
[Proposed Jira workflow](docs/software-factory.md#proposed-jira-workflow)

## GCP deployment

Start with `make terraform-test` for credential-free checks. Follow the
[bootstrap guide](docs/deployment.md#one-time-setup-per-environment) before
running `make operator-plan ENV=staging` and `make bootstrap-plan ENV=staging`. Staging releases
are manual with no second approval. Merging a PR into `main` requests
[production approval](docs/deployment.md#independent-approval) in GitHub Actions.