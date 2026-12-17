# kv-plattformquiz

## Repository layout

- [src/backend/](src/backend/) — Python and FastAPI backend.
- [src/frontend/](src/frontend/) — React frontend, including Bun unit tests.

See [AGENTS.md](AGENTS.md) for repository-wide technology requirements.

## Run locally

Run `docker compose up --build` and open [Plattformquiz](http://localhost:5173).
The React page checks `/api/health` on load. Select **Check again** to retry.
This checks FastAPI, not the PostgreSQL service.

Without Docker, start the backend with `make run`. In a second terminal:

```sh
cd src/frontend
bun install --frozen-lockfile
bun run dev
```

Vite forwards `/api` to `http://127.0.0.1:8080` by default. For a different
backend port, use `BACKEND_URL=http://127.0.0.1:9000 bun run dev`.

## Run the backend

```sh
docker build -t quiz-backend src/backend
docker run --rm -p 127.0.0.1:8080:8080 quiz-backend
```

Open [API docs](http://localhost:8080/docs) or [the health endpoint](http://localhost:8080/api/health).
The health check does not require a database.

To run locally with uv and automatic reload, use the repository root:

```sh
make run
```

Use `make run PORT=9000` to change the port. Stop the server with Ctrl+C.

## Supervised software factory

For one authorized delivery, use `/factory-deliver QUIZ-123 authorize publication and Jira updates`
in VS Code Agent chat. See [operator setup and merge follow-up](docs/software-factory.md#operator-assisted-delivery).
For read-only planning, use the orchestrator instead.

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