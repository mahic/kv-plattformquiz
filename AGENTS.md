# Technology requirements

These requirements apply to the entire repository.

## Backend

- Keep all backend code, including tests, in `src/backend/`.
- Build the backend with Python and FastAPI.
- Use PostgreSQL as the database.
- Run integration tests against a PostgreSQL instance started by Testcontainers.
- Provide a `Dockerfile` that builds the deployable backend image.

## Frontend

- Keep all frontend code, including tests, in `src/frontend/`.
- Build the frontend with React using Bun as the runtime and toolchain.
- Write and run all frontend unit tests with Bun's built-in test runner (`bun test`).

## Local development

- Provide a Docker Compose YAML file that starts the backend, frontend, and PostgreSQL locally with `docker compose up`.
