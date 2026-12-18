#!/usr/bin/env bash
set -euo pipefail

test "$(id -u)" != 0
test ! -S /var/run/docker.sock
test ! -e /run/secrets
test ! -d /home/agent/.ssh
test ! -d /home/agent/.config/gh
test -z "${GH_TOKEN:-}${GITHUB_TOKEN:-}${COPILOT_GITHUB_TOKEN:-}"
if touch /usr/local/factory-write-probe 2>/dev/null; then
  echo "ERROR: container root filesystem is writable" >&2
  exit 1
fi
if touch /workspace/.github/factory-write-probe 2>/dev/null; then
  echo "ERROR: factory policy mount is writable" >&2
  exit 1
fi

for attempt in {1..30}; do
  if curl --silent --fail --connect-timeout 2 --max-time 5 https://registry.npmjs.org/bun >/dev/null; then
    break
  fi
  if [[ "$attempt" == 30 ]]; then
    echo "ERROR: approved registry is unreachable through the proxy" >&2
    exit 1
  fi
  sleep 1
done
status=$(curl --silent --output /dev/null --write-out '%{http_connect}' \
  --connect-timeout 5 --max-time 10 https://example.com || true)
test "$status" = 403
if curl --noproxy '*' --silent --connect-timeout 2 --max-time 3 https://1.1.1.1 >/dev/null; then
  echo "ERROR: direct internet access bypassed the proxy" >&2
  exit 1
fi
copilot --version
copilot --help | grep -q -- --disable-builtin-mcps
python --version
uv --version
bun --version
echo "PASS: non-root, read-only root/policy, no host credentials/socket, allowed HTTPS, denied domain and denied direct HTTPS."
