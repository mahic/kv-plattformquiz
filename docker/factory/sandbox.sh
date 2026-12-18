#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
action=${1:-}
ticket=${2:-}
role=${3:-factory-requirements}
cd "$root"

if [[ "$action" == build ]]; then
  docker compose --env-file /dev/null -f docker/factory/compose.yaml -p kv-factory-build build agent proxy publisher
  exit
fi
if [[ ! "$ticket" =~ ^QUIZ-[1-9][0-9]*$ ]]; then
  echo "Specify TICKET=QUIZ-<positive integer>" >&2
  exit 1
fi
if [[ "$action" == start || "$action" == agent ]]; then
  case "$role" in
    factory-orchestrator|factory-requirements|factory-architect|factory-backend|factory-frontend|factory-docs|factory-tester|factory-code-review|factory-compliance) ;;
    *) echo "Unknown factory role: $role" >&2; exit 1 ;;
  esac
fi
if [[ "$action" == publication ]]; then
  for step in publication-login publication-prepare publication-shell; do
    bash "$root/docker/factory/sandbox.sh" "$step" "$ticket"
  done
  exit
fi
if [[ "$action" == publication-token ]]; then
  url="https://github.com/settings/personal-access-tokens/new?name=factory-$ticket-publication&description=Publish+reviewed+factory+changes+for+$ticket&target_name=mahic&expires_in=1&contents=write&pull_requests=write&user_copilot_requests=read"
  printf '%s\n' \
    "Create a fine-grained token named factory-$ticket-publication:" \
    "  Resource owner: mahic" \
    "  Repository access: Only select repositories -> mahic/kv-plattformquiz" \
    "  Repository permissions: Contents read/write; Pull requests read/write" \
    "  Account permissions: Copilot Requests read-only" \
    "  Metadata read-only is automatic; grant no other permissions." \
    "  Expiration: 1 day (or the shortest duration permitted by your organization)." \
    "The form prefills the name, description, owner, expiry and permissions; verify Copilot Requests read-only." \
    "Select ONLY mahic/kv-plattformquiz, review every setting, then select Generate token." \
    "Paste the result ONLY into: make sandbox-publication-login TICKET=$ticket" \
    "Do not paste it into this terminal, chat, a Make argument, or a host environment variable." \
    "Creation page: $url"
  if command -v open >/dev/null 2>&1; then
    open "$url"
  elif command -v xdg-open >/dev/null 2>&1; then
    xdg-open "$url"
  else
    echo "No browser launcher found. Open the printed URL manually." >&2
    exit 1
  fi
  exit
fi
project="kv-factory-$(printf '%s' "$ticket" | tr '[:upper:]' '[:lower:]')"
compose=(docker compose --env-file /dev/null -f docker/factory/compose.yaml -p "$project")

if [[ "$action" == start ]]; then
  workspace=$(docker volume ls --filter "name=^${project}_workspace$" --format '{{.Name}}')
  case "$workspace" in
    "")
      steps=(build init check login agent)
      ;;
    "${project}_workspace")
      echo "Resuming $project; preserving its workspace and existing login."
      steps=(build check agent)
      ;;
    *)
      echo "Unexpected workspace lookup result; refusing to initialize or resume." >&2
      exit 1
      ;;
  esac
  for step in "${steps[@]}"; do
    bash "$root/docker/factory/sandbox.sh" "$step" "$ticket" "$role"
  done
  exit
fi

case "$action" in
  init|stop|delete) ;;
  login|mcp-setup|agent|check|export|publication-login|publication-prepare|publication-shell)
    if ! docker volume inspect "${project}_workspace" >/dev/null 2>&1; then
      echo "Initialize this ticket with sandbox-init before using it." >&2
      exit 1
    fi
    ;;
esac

case "$action" in
  init)
    if docker volume inspect "${project}_workspace" >/dev/null 2>&1; then
      echo "Sandbox already exists; resume it or explicitly delete it before initializing again." >&2
      exit 1
    fi
    base=$(git rev-parse HEAD)
    echo "Copying committed snapshot $base only (no .git, ignored or untracked files)."
    git archive "$base" | "${compose[@]}" run --rm -T seed \
      sh -ec 'tar -x -C /workspace; cp -a /workspace/.github/. /policy/; printf "%s\n" "$1" > /workspace/.factory-base' sh "$base"
    "${compose[@]}" up -d agent
    "${compose[@]}" exec -T agent sh -ec \
      'git init -b "$1"; git config core.hooksPath /dev/null; git add .; git -c user.name=Sandbox -c user.email=sandbox@localhost commit -q -m "Sandbox baseline"; printf "%s\n" "/.github/.factory-baseline" "/.github/.factory-sourcebase" >> .git/info/exclude' sh "factory/$ticket"
    "${compose[@]}" run --rm -T seed sh -ec \
      'git -C /workspace rev-parse HEAD > /policy/.factory-baseline; printf "%s\n" "$1" > /policy/.factory-sourcebase' sh "$base"
    echo "Initialized $project. Run sandbox-check, then sandbox-login."
    ;;
  login)
    "${compose[@]}" up -d agent
    "${compose[@]}" exec agent copilot login --with-token
    ;;
  mcp-setup)
    "${compose[@]}" up -d agent
    "${compose[@]}" exec -T agent sh -ec \
      'if test -e /workspace/.mcp.json; then
         if ! cmp -s /dev/stdin /workspace/.mcp.json; then
           echo "Existing .mcp.json differs; reconcile it manually before setup." >&2
           exit 1
         fi
       else
         (set -C; cat > /workspace/.mcp.json)
       fi' < .mcp.json
    echo "CLI MCP configuration installed. Restart the agent session and authenticate Atlassian interactively."
    ;;
  agent)
    "${compose[@]}" up -d agent
    "${compose[@]}" exec agent copilot --no-auto-update --disable-builtin-mcps --disable-client-telemetry --agent "$role"
    ;;
  check)
    "${compose[@]}" up -d agent
    boundary=$(docker network inspect "${project}_sandbox" \
      --format '{{.Internal}} {{index .Options "com.docker.network.bridge.gateway_mode_ipv4"}}')
    if [[ "$boundary" != "true isolated" ]]; then
      echo "Sandbox network must be internal with isolated gateway mode." >&2
      exit 1
    fi
    "${compose[@]}" exec -T agent bash /opt/factory/verify.sh
    ;;
  export)
    "${compose[@]}" exec -T agent sh -ec \
      'git add --all; git diff --cached --check; git diff --cached --binary "$(cat .github/.factory-baseline)"'
    ;;
  publication-login)
    "${compose[@]}" up -d publisher
    "${compose[@]}" exec publisher bash /opt/factory/publication.sh login
    ;;
  publication-prepare)
    "${compose[@]}" up -d agent publisher
    base=$("${compose[@]}" exec -T agent cat .github/.factory-sourcebase)
    "${compose[@]}" exec -T agent sh -ec \
      'git add --all; git diff --cached --check; git diff --cached --binary "$(cat .github/.factory-baseline)"' \
      | "${compose[@]}" exec -T publisher bash /opt/factory/publication.sh prepare "$ticket" "$base"
    ;;
  publication-shell)
    "${compose[@]}" up -d publisher
    "${compose[@]}" exec publisher bash /opt/factory/publication.sh shell
    ;;
  stop)
    "${compose[@]}" --profile publication --profile setup down
    ;;
  delete)
    "${compose[@]}" --profile publication --profile setup down --volumes
    ;;
  *)
    echo "Use start, build, init, login, mcp-setup, agent, check, export, publication, publication-token, publication-login, publication-prepare, publication-shell, stop or delete." >&2
    exit 1
    ;;
esac
