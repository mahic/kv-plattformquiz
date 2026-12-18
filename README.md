# kv-plattformquiz

## Repository layout

- [src/backend/](src/backend/) — Python and FastAPI backend.
- [src/frontend/](src/frontend/) — React frontend, including Bun unit tests.

See [AGENTS.md](AGENTS.md) for repository-wide technology requirements.

## Run locally

### Full stack with Compose

From the repository root, run `docker compose up --build`. Compose waits
for PostgreSQL 16 to be healthy before starting the backend, which connects
to `postgres:5432`. Open [Plattformquiz](http://localhost:5173).

### Front page (QUIZ-5)

The front page fetches `GET /api/quizzes` and lists all persisted quiz names
in deterministic, numeric ID ascending order. It uses official Kartverket
React components, green CSS and Inter (loaded from an external font CDN,
with a sans-serif fallback). Loading, empty and error states are shown;
select **Retry** after an error to fetch again.

The endpoint returns HTTP 200 with a JSON array shaped like
`[{"id":"2","name":"Example quiz"}]`: IDs are decimal strings, names are
strings, and an empty database returns `[]`. Database query failures return
HTTP 503 with `{"detail":"Database unavailable"}`.

The existing `quizzes` table is reused without seed data. Names are display-only:
there is no quiz navigation. The health demo has been removed from the page,
but `/api/health` and `/api/ping` retain their existing behavior.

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
or check the endpoints from another terminal:

```sh
curl -i http://localhost:8080/api/health
curl -i http://localhost:8080/api/ping
curl -i http://localhost:8080/api/quizzes
```

- `/api/health` runs `SELECT 1` and returns HTTP 200 with `{"status":"ok"}`.
- `/api/ping` reads `quizzes.id` and returns HTTP 200 with the JSON string
  `"pong"` even when the table is empty.

After startup, a failed database query returns HTTP 503 with
`{"detail":"Database unavailable"}`. If `quizzes` is missing, ping can
fail while health still succeeds.

## Local checks

Run these wrappers from the repository root. Prerequisites: Bun on `PATH`,
uv and Python 3.13, and Docker running for backend Testcontainers tests and
the image build.

- `make check` — backend and frontend checks.
- `make check-backend` — locked uv sync, Ruff, Pyright, pytest and backend
  Docker image build.
- `make check-frontend` — frozen Bun install, lint, typecheck, `bun test`
  and production build.

### Reproduce acceptance evidence

Run `make acceptance-setup` once to install the locked frontend dependencies
and Playwright Chromium. Then run `make acceptance` for all local checks plus
live API/browser acceptance tests. Use `make acceptance-live` to rerun just
the live scenarios after dependencies are installed.

The live suite builds a separate Compose project with fresh PostgreSQL data
and an automatically allocated localhost port. It checks empty and populated
lists, ordering, duplicate names, exact bigint IDs, escaped text, green styling,
mobile overflow, an actual database outage and keyboard retry recovery.
It removes its containers and volumes afterward, including on test failure.
The normal development Compose project is not modified. If the process is
forcibly killed, remove its project with
`docker compose -f src/frontend/compose.acceptance.yaml -p quiz-acceptance-<pid> down --volumes`.

Keep the terminal results and the revision/worktree state printed by
`make acceptance` with the PR evidence. These local checks do not replace
external CI, security reports or human review. Live CDN font delivery and
subjective visual review remain manual; the browser suite checks the configured
font and measured layout/styles.

## Supervised software factory

To run factory roles in Docker-isolated Copilot CLI sessions, see the
[sandbox setup](docs/factory-sandboxes.md). Start with `make sandbox-build`.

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