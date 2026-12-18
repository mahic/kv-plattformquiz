#!/usr/bin/env bash
set -euo pipefail

repository=mahic/kv-plattformquiz
token_file="$HOME/.config/factory/publication-token"
action=${1:-}

load_token() {
  if [[ ! -s "$token_file" ]]; then
    echo "Run sandbox-publication-login first." >&2
    exit 1
  fi
  IFS= read -r GH_TOKEN < "$token_file"
  export GH_TOKEN
}

case "$action" in
  login)
    if [[ ! -t 0 ]]; then
      echo "Publication login requires an interactive terminal inside the container." >&2
      exit 1
    fi
    read -r -s -p "Repository-scoped fine-grained GitHub token: " token
    printf '\n'
    if [[ "$token" != github_pat_* ]]; then
      echo "Use a fine-grained personal token, not a Copilot or broad OAuth token." >&2
      exit 1
    fi
    export GH_TOKEN="$token"
    name=$(gh api "repos/$repository" --jq .full_name)
    if [[ "$name" != "$repository" ]]; then
      echo "Token did not resolve the expected repository." >&2
      exit 1
    fi
    umask 077
    mkdir -p "$(dirname "$token_file")"
    printf '%s\n' "$token" > "$token_file"
    unset token GH_TOKEN
    echo "Publication credential stored only in this container's dedicated home volume."
    ;;
  prepare)
    ticket=${2:-}
    base=${3:-}
    if [[ ! "$ticket" =~ ^QUIZ-[1-9][0-9]*$ || ! "$base" =~ ^([0-9a-f]{40}|[0-9a-f]{64})$ ]]; then
      echo "Expected a QUIZ ticket and full recorded source SHA." >&2
      exit 1
    fi
    load_token
    if [[ -e /workspace/repository || -e /workspace/change.patch ]]; then
      echo "Publication snapshot already exists; inspect/reconcile it instead of overwriting." >&2
      exit 1
    fi
    cat > /workspace/change.patch
    if [[ ! -s /workspace/change.patch ]]; then
      echo "No changes to publish." >&2
      exit 1
    fi
    git config --global core.hooksPath /dev/null
    gh auth setup-git --hostname github.com
    git clone --no-checkout "https://github.com/$repository.git" /workspace/repository
    cd /workspace/repository
    git fetch origin main
    git fetch origin "$base"
    git merge-base --is-ancestor "$base" origin/main
    git switch --no-track -c "factory/$ticket" "$base"
    git apply --check --index /workspace/change.patch
    git apply --index /workspace/change.patch
    git diff --cached --check
    git diff --cached --stat
    echo "Publication base: $base"
    printf 'Publication tree: '
    git write-tree
    echo "Snapshot prepared, NOT committed or published. Review it and verify local evidence before publication."
    ;;
  shell)
    load_token
    if [[ ! -d /workspace/repository/.git ]]; then
      echo "No prepared publication checkout; entering /workspace for diagnosis only." >&2
      cd /workspace
    else
      cd /workspace/repository
    fi
    export GH_REPO="$repository"
    exec bash --noprofile --norc
    ;;
  *)
    echo "Use login, prepare or shell." >&2
    exit 1
    ;;
esac
