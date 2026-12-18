ifeq ($(origin ENV),undefined)
-include .env
else
ifneq ($(ENV),staging)
ifneq ($(ENV),production)
$(error ENV must be staging or production)
endif
endif
include .env.$(ENV)
ifneq ($(GCP_ENVIRONMENT),$(ENV))
$(error GCP_ENVIRONMENT in .env.$(ENV) must be $(ENV))
endif
endif

GCP_REGION ?= europe-west1
GITHUB_REPOSITORY ?= mahic/kv-plattformquiz
export TF_VAR_project_id := $(GCP_PROJECT_ID)
export TF_VAR_region := $(GCP_REGION)
export TF_VAR_environment := $(GCP_ENVIRONMENT)
export TF_VAR_github_repository := $(GITHUB_REPOSITORY)
export TF_STATE_BUCKET ?= $(GCP_PROJECT_ID)-terraform-state
export BOOTSTRAP_STATE_BUCKET ?= $(GCP_PROJECT_ID)-bootstrap-state
export BOOTSTRAP_SERVICE_ACCOUNT ?= quiz-bootstrap@$(GCP_PROJECT_ID).iam.gserviceaccount.com
export TF_VAR_runtime_service_account ?= quiz-runtime@$(GCP_PROJECT_ID).iam.gserviceaccount.com
export TF_VAR_image

OPERATOR := terraform -chdir=infra/gcp/operator
BOOTSTRAP := terraform -chdir=infra/gcp/bootstrap
APP := terraform -chdir=infra/gcp/application
INIT_FLAGS := -input=false -lockfile=readonly

PORT ?= 8080

.PHONY: run plan init check-project bootstrap-init bootstrap-plan bootstrap-apply bootstrap-outputs terraform-test
.PHONY: operator-init operator-plan operator-apply operator-outputs bootstrap-login bootstrap-migrate
.PHONY: check check-backend check-frontend
.PHONY: acceptance acceptance-live acceptance-setup
.PHONY: sandbox-build sandbox-init sandbox-login sandbox-agent sandbox-check sandbox-export sandbox-stop sandbox-delete
.PHONY: sandbox-publication-login sandbox-publication-prepare sandbox-publication-shell
.PHONY: sandbox-publication-token
.PHONY: sandbox-start sandbox-publication
.PHONY: sandbox-mcp-setup
.PHONY: sandbox-jira-callback

TICKET ?=
ROLE ?= factory-requirements
CALLBACK_PORT ?=

sandbox-start:
	bash docker/factory/sandbox.sh start "$(TICKET)" "$(ROLE)"

sandbox-build:
	bash docker/factory/sandbox.sh build

sandbox-init:
	bash docker/factory/sandbox.sh init "$(TICKET)"

sandbox-login:
	bash docker/factory/sandbox.sh login "$(TICKET)"

sandbox-mcp-setup:
	bash docker/factory/sandbox.sh mcp-setup "$(TICKET)"

sandbox-jira-callback:
	python3 docker/factory/oauth-relay.py "$(TICKET)" "$(CALLBACK_PORT)"

sandbox-agent:
	bash docker/factory/sandbox.sh agent "$(TICKET)" "$(ROLE)"

sandbox-check:
	bash docker/factory/sandbox.sh check "$(TICKET)"

sandbox-export:
	bash docker/factory/sandbox.sh export "$(TICKET)"

sandbox-stop:
	bash docker/factory/sandbox.sh stop "$(TICKET)"

sandbox-delete:
	bash docker/factory/sandbox.sh delete "$(TICKET)"

sandbox-publication-login:
	bash docker/factory/sandbox.sh publication-login "$(TICKET)"

sandbox-publication-token:
	bash docker/factory/sandbox.sh publication-token "$(TICKET)"

sandbox-publication:
	bash docker/factory/sandbox.sh publication "$(TICKET)"

sandbox-publication-prepare:
	bash docker/factory/sandbox.sh publication-prepare "$(TICKET)"

sandbox-publication-shell:
	bash docker/factory/sandbox.sh publication-shell "$(TICKET)"

plan: init
	@: "$${TF_VAR_image:?Set TF_VAR_image to the full backend image digest}"
	$(APP) plan -input=false -lock-timeout=5m

run:
	cd src/backend && uv run --locked --python 3.13 uvicorn main:app --reload --port "$(PORT)"

check: check-backend check-frontend

check-backend:
	cd src/backend && uv sync --locked
	cd src/backend && uv run --locked ruff check .
	cd src/backend && uv run --locked pyright
	cd src/backend && uv run --locked python -m pytest
	docker build -t quiz-backend:build src/backend

check-frontend:
	cd src/frontend && bun install --frozen-lockfile
	cd src/frontend && bun run lint
	cd src/frontend && bun run typecheck
	cd src/frontend && bun test
	cd src/frontend && bun run build

acceptance: check
	$(MAKE) acceptance-live
	@echo "Acceptance checks passed. Record this revision and any worktree changes:"
	git rev-parse HEAD
	git status --short
	@echo "External CI, security reports and human approval must be verified separately."

acceptance-setup:
	cd src/frontend && bun install --frozen-lockfile
	cd src/frontend && bunx --no-install playwright install chromium

acceptance-live:
	cd src/frontend && bun test ./tests/acceptance/landing.ts --timeout 120000

init: check-project
	$(APP) init $(INIT_FLAGS) -reconfigure \
		-backend-config="bucket=$${TF_STATE_BUCKET:?Set TF_STATE_BUCKET}" \
		-backend-config="prefix=quiz/$$TF_VAR_project_id"

check-project:
	@if [ -z "$(ENV)" ] && { [ -f .env.staging ] || [ -f .env.production ]; }; then \
		echo "Specify ENV=staging or ENV=production" >&2; exit 1; \
	fi
	@echo "$$TF_VAR_project_id" | grep -Eq '^[a-z][a-z0-9-]{4,28}[a-z0-9]$$' || \
		{ echo "Set a valid GCP_PROJECT_ID in the selected environment file" >&2; exit 1; }
	@echo "Target: $$TF_VAR_environment ($$TF_VAR_project_id)"

operator-init: check-project
	$(OPERATOR) init $(INIT_FLAGS) -reconfigure \
		-backend-config="path=$$TF_VAR_project_id.tfstate"

operator-plan: operator-init
	$(OPERATOR) plan -input=false

operator-apply: operator-init
	$(OPERATOR) apply

operator-outputs: operator-init
	$(OPERATOR) output bootstrap_variables

bootstrap-login: check-project
	gcloud auth application-default login --impersonate-service-account="$$BOOTSTRAP_SERVICE_ACCOUNT"

BOOTSTRAP_CONFIG = -backend-config="bucket=$${BOOTSTRAP_STATE_BUCKET:?Set BOOTSTRAP_STATE_BUCKET}" \
	-backend-config="prefix=bootstrap/$$TF_VAR_project_id"

bootstrap-init: check-project
	@test ! -e "infra/gcp/bootstrap/$$TF_VAR_project_id.tfstate" || \
		{ echo "Existing local state: follow the bootstrap migration guide first" >&2; exit 1; }
	$(BOOTSTRAP) init $(INIT_FLAGS) -reconfigure $(BOOTSTRAP_CONFIG)

bootstrap-migrate: check-project
	@test -s "infra/gcp/bootstrap/$$TF_VAR_project_id.tfstate" && \
		jq -e --arg path "$$TF_VAR_project_id.tfstate" \
		'.backend.type == "local" and .backend.config.path == $$path' \
		infra/gcp/bootstrap/.terraform/terraform.tfstate >/dev/null || \
		{ echo "Expected the previous local backend for this project; see migration guide" >&2; exit 1; }
	$(BOOTSTRAP) init -lockfile=readonly -migrate-state $(BOOTSTRAP_CONFIG)

bootstrap-plan: bootstrap-init
	$(BOOTSTRAP) plan -input=false -lock-timeout=5m

bootstrap-apply: bootstrap-init
	$(BOOTSTRAP) apply

bootstrap-outputs: bootstrap-init
	$(BOOTSTRAP) output

terraform-test:
	terraform -chdir=infra/gcp fmt -check -recursive
	$(OPERATOR) init -backend=false $(INIT_FLAGS)
	$(OPERATOR) validate
	$(OPERATOR) test $(TEST_FLAGS)
	$(BOOTSTRAP) init -backend=false $(INIT_FLAGS)
	$(BOOTSTRAP) validate
	$(BOOTSTRAP) test $(TEST_FLAGS)
	$(APP) init -backend=false $(INIT_FLAGS)
	$(APP) validate
	$(APP) test $(TEST_FLAGS)
