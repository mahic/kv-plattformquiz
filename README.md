# kv-plattformquiz

## Repository layout

- [src/backend/](src/backend/) — Python and FastAPI backend.
- [src/frontend/](src/frontend/) — React frontend, including Bun unit tests.

See [AGENTS.md](AGENTS.md) for repository-wide technology requirements.

## Run locally

### Full stack with Compose

From the repository root, run `docker compose up --build`. Compose waits
for PostgreSQL 16 to be healthy before starting the backend, which connects
to `postgres:5432`. Open [Plattformquiz](http://localhost:5173). The page
checks `/api/health` on load. Select **Check again** to retry.

### Run the backend on the host

Instead of starting the full stack, run only PostgreSQL in Compose. From
the repository root, use the published port `localhost:5433` and the
local-only Compose credentials to start the backend with uv and auto-reload:

```sh
docker compose up -d --wait postgres
export PGHOST=localhost PGPORT=5433 PGDATABASE=quiz PGUSER=quiz
export PGPASSWORD=local-development-only
make run
```

Use `make run PORT=9000` to change the API port. Stop the server with Ctrl+C.
For the frontend, run in a second terminal:

```sh
cd src/frontend
bun install --frozen-lockfile
bun run dev
```

Vite forwards `/api` to `http://127.0.0.1:8080` by default. For a different
backend port, use `BACKEND_URL=http://127.0.0.1:9000 bun run dev`.

### Verify the local backend

In both setups, FastAPI runs Alembic migrations to `head` before serving
requests. The initial migration creates `quizzes`. If the database connection
or migration fails, the backend cannot start.

With the default port, open the [API docs](http://localhost:8080/docs)
or check both endpoints from another terminal:

```sh
curl -i http://localhost:8080/api/health
curl -i http://localhost:8080/api/ping
```

- `/api/health` runs `SELECT 1` and returns HTTP 200 with `{"status":"ok"}`.
- `/api/ping` reads `quizzes.id` and returns HTTP 200 with the JSON string
  `"pong"` even when the table is empty.

After startup, a failed database query returns HTTP 503 with
`{"detail":"Database unavailable"}`. If `quizzes` is missing, ping can
fail while health still succeeds.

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