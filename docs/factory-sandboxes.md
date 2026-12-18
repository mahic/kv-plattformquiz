# Docker-isolated factory sessions

This is an opt-in manual alternative to the host VS Code subagents. Each
ticket gets a Copilot CLI container, a copied committed checkout, a separate
Copilot home and a restricted HTTPS proxy. The operator remains on the host
and owns approvals, Git publication and deployment. Git publication can run in the
separate operator-controlled container described below. It does not make
`/factory-deliver` automatically delegate into Docker.

## Start one ticket

Prerequisites: Docker Engine 28+ with Compose, Git and an active Copilot subscription.
Review the committed snapshot before copying it: the sandbox receives all
tracked files, including any accidentally committed secrets. Untracked and
ignored files, the host `.git`, SSH keys, GitHub CLI login, ignored `.env` files and
Docker socket are not mounted or copied from the host.

```sh
make sandbox-start TICKET=QUIZ-123
```

`sandbox-start` builds the images, initializes a fresh ticket workspace, checks
its boundaries, prompts for Copilot login and opens the requirements agent,
in that order. If the ticket workspace already exists, it preserves the
workspace and login, skips initialization and login, and runs build, check and
agent instead. It stops immediately if any step fails. Use `ROLE=factory-orchestrator`
or another approved role to select the first session. It does not automatically
run all specialists or approve a plan. Atlassian MCP must be configured and
authenticated separately; this target authenticates only Copilot.

The individual `sandbox-build`, `sandbox-init`, `sandbox-check`, `sandbox-login`
and `sandbox-agent` targets remain available. Rerun `sandbox-start` to resume,
or use `make sandbox-agent TICKET=QUIZ-123 ROLE=factory-requirements` to open
only the agent session. If login was never completed or has expired, use
`make sandbox-login TICKET=QUIZ-123`. Initialization never overwrites existing work.

`sandbox-init` copies **HEAD**, not uncommitted edits, and records its SHA in
`.factory-base`. It refuses to overwrite an existing ticket workspace. CLI,
Bun and uv use exact release versions; Python 3.13 and Node 24 use versioned
image tags, not immutable digests. Automatic CLI updates and client telemetry
are disabled at runtime. Image builds require ordinary Docker build-time network
access; runtime egress restrictions are not build-time restrictions.

For login, enter a dedicated fine-grained personal token in the CLI's
non-echoing prompt. Use only the **Copilot Requests** account permission,
with no repository write or administration permissions. Never use the host
`gh` token, production credentials, or a broad OAuth token. The token is
deliberately stored in the ticket's Copilot home volume: the CLI and container
processes can access it. This isolates host credentials; it does not hide the
Copilot credential from a malicious agent. Revoke it after the run.

Keep interactive approvals enabled. Do not enable `--allow-all`, install MCP
servers except the Atlassian MCP server, or plugins, or trust unreviewed repository hooks. Built-in MCP servers remain disabled. The operator may configure the
explicitly approved external Atlassian MCP server.
The operator may configure the explicitly approved Atlassian MCP server.
The orchestrator may retrieve Jira requirements and, with explicit
ticket-scoped authorization, append comments and perform approved transitions.
Other MCP servers and plugins remain prohibited unless separately approved.
Repository agent profiles remain unchanged. Their read/search/edit/execute/agent
aliases are supported by custom-agent configuration, but tool declarations
are not an OS permission boundary. Unavailable MCP tools remain unavailable.
Check the selected agent in the CLI before issuing an assignment.

### CLI MCP configuration

VS Code uses `.vscode/mcp.json` with a `servers` key. Copilot CLI uses the
repository-root `.mcp.json` with a `mcpServers` key; the repository provides both
with the same approved Atlassian endpoint. Keep the VS Code file for VS Code.
Neither file contains credentials.

New sandboxes receive `.mcp.json` when it is part of committed HEAD. For an
existing sandbox, exit the current CLI session and run:

```sh
make sandbox-mcp-setup TICKET=QUIZ-123
make sandbox-agent TICKET=QUIZ-123 ROLE=factory-orchestrator
```

Setup copies only the CLI configuration, preserves the workspace and login,
and refuses to replace a differing existing `.mcp.json`. The copied file is
part of the workspace and may appear in exported changes. Authenticate
Atlassian interactively through the CLI's MCP controls before requesting Jira
operations. Configuration migration does not authenticate Copilot or Jira,
and the actual container OAuth flow still requires verification.

If the host browser's OAuth redirect fails at `127.0.0.1:<port>/callback`,
keep the authentication session open. The CLI callback listener may be bound
to container loopback, which ordinary Docker port publishing cannot reach.
In a second host terminal (Python 3 required), run:

```sh
make sandbox-jira-callback TICKET=QUIZ-123 CALLBACK_PORT=36255
```

Use the actual port from the redirect, then refresh the failed browser page.
Never paste the full callback URL, authorization code or state into chat or
Make arguments. The relay binds only host `127.0.0.1`, forwards only the
`/callback` path through `docker exec` to container loopback, and does not log
callback URLs. It does not publish container ports or change the network.
It exits after a successful HTTP response or five minutes; Ctrl-C stops it.
Verify login in Copilot afterward. If authentication timed out, start it again
and use its new callback port. Local processes and privileged host users can
still access or inspect the relay; use only during the approved login.

## Supervised handoffs

Run requirements, architecture, writers, tester and both reviewers as separate
fresh CLI sessions, one at a time. Change `ROLE` to the corresponding
`factory-*` name. Supply the approved paths, criteria, contracts, base SHA and
prior results explicitly. Do not share one reviewer's verdict with the other.
Read-only roles still have a writable checkout; their no-edit restriction
remains a reviewed workflow rule, not a filesystem guarantee.

Writers can use Python/uv and Bun inside the sandbox. There is deliberately no
Docker daemon/socket or privileged Docker-in-Docker. PostgreSQL Testcontainers,
Docker image builds, live acceptance and final verification run under the
host operator, after reviewing the exported changes. Never mark those checks
passed based on sandbox lint or unit tests.

Export from a second host terminal:

```sh
make --no-print-directory -s sandbox-export TICKET=QUIZ-123 > /tmp/QUIZ-123.patch
git apply --stat /tmp/QUIZ-123.patch
git apply --check /tmp/QUIZ-123.patch
# Inspect the full patch, approved scope and base before applying.
git apply /tmp/QUIZ-123.patch
make acceptance
```

The export includes committed, staged, unstaged and new changes relative to
the initial sandbox commit recorded in the read-only policy volume; it stages them in the
isolated checkout but never commits or pushes host changes. It is not
automatically safe to apply. Reject secrets, unrelated files and changes to
policies/CI. The `.factory-base` marker is part of the sandbox baseline, not
the exported patch. Apply only onto the recorded base or reconcile manually.
New edits invalidate old test/review evidence. Publish only through the host
operator's authorized workflow; this setup never merges; Jira writes require explicit ticket-scoped authorization.

## Publication without a host GitHub token

Engineering agents never receive the GitHub push token. A separate **operator**
container has Git, GitHub CLI and an editor, but no Copilot CLI, agent runtime,
host mounts or shared engineering workspace/home. Its dedicated publication
home and checkout volumes are not mounted in the agent or seed services.
It uses the same restricted proxy. This is interactive human publication,
not autonomous factory-agent publication; factory policy remains unchanged.

Create a separate fine-grained token with access to **only**
`mahic/kv-plattformquiz`, **Contents: read/write**, **Pull requests: read/write**
and the mandatory metadata access. The token creation target also requests
**Copilot Requests: read-only** as an account permission. This combined token
must remain in the publication container: continue using a separate
Copilot-only token for the engineering agent. Do not grant workflow, administration,
organization or unrelated repository permissions. Set a short expiry.
Enter it only in the publication container's non-echoing prompt:

```sh
make sandbox-publication-token TICKET=QUIZ-123
make sandbox-publication TICKET=QUIZ-123
```

`sandbox-publication` prompts for the publication token, prepares the separate
checkout and opens the operator shell, stopping on the first failure. It never
commits, pushes or creates a PR. Use it only after scope review, verification
and publication approval. The individual `sandbox-publication-login`,
`sandbox-publication-prepare` and `sandbox-publication-shell` targets remain
available for explicit recovery and resuming a prepared checkout; preparation
refuses to overwrite an existing snapshot.

The token target opens GitHub's creation page with a ticket-specific name and
description, owner `mahic`, one-day expiry, and Contents and Pull requests write
permissions and Copilot Requests read-only prefilled through URL parameters.
Verify that **Account permissions > Copilot Requests** is set to read-only.
The GitHub URL parameter for this account permission is
`user_copilot_requests=read`, not `copilot_requests=read`.
Repository selection is not
prefilled: select **Only select repositories** and **mahic/kv-plattformquiz**.
Verify all settings before selecting **Generate token** yourself; GitHub may
apply account or organization restrictions. The target does not create,
retrieve, read or save the token and does not use host GitHub CLI authentication.
Form permissions are not enforced by this helper. The browser creation step
may require signing in to GitHub.

Do not put this token in a host environment variable, Make argument, shell
command, repository file, `.env`, image build argument or transcript.
The helper stores it with restrictive file permissions in the publication
home and sets `GH_TOKEN` only inside that container, as recommended for
fine-grained tokens. Host `gh auth login` is not required or used.
The Docker daemon still owns the volume and processes: a privileged host
administrator can inspect them. Use a remote dedicated Docker VM if the
credential must never reside on the developer machine's hardware.

Prepare requires a newly initialized sandbox with the read-only
`.github/.factory-sourcebase` marker. For an older sandbox, export/review its
work before reinitializing; never delete work blindly. Preparation copies a
patch, including committed/staged/unstaged/new changes, into a **separate fresh
clone**. It verifies the recorded source base is on `origin/main`, applies and
stages the patch, and prints the exact publication tree. No host checkout or
Git configuration is used. Repeated preparation refuses to overwrite an
existing snapshot; failed clone/apply/authentication must be reconciled
manually, not silently retried. Only initialize from the approved main base.

In the publication shell, inspect the full staged diff and compare its tree
with the host-verified acceptance evidence and both independent reviews.
Reject unrelated files, credentials and changes to CI/policies. If necessary,
export this publication diff for host verification; no token is part of it.
Any snapshot change requires new checks/reviews. Then perform the already
authorized operator workflow, with the actual ticket substituted:

```sh
git diff --cached --binary
git diff --cached --check
git write-tree
git status --short
# Set your Git author identity in this checkout; do not use agent-generated credentials.
git config user.name "Your Git author name"
git config user.email "Your Git author email"
# Confirm the remote branch and existing PR are absent before the first publication.
git ls-remote --heads origin refs/heads/factory/QUIZ-123
gh pr list --repo mahic/kv-plattformquiz --state all --head factory/QUIZ-123
# Preserve the template structure and fill in exact evidence and remaining checks.
cp .github/pull_request_template.md /workspace/pr-body.md
nano /workspace/pr-body.md
git commit -m "QUIZ-123: approved summary" \
  -m "Co-authored-by: Copilot <223556219+Copilot@users.noreply.github.com>"
git log -1 --format='%H%n%T%n%P'
git status --short
git push -u origin HEAD:refs/heads/factory/QUIZ-123
gh pr create --repo mahic/kv-plattformquiz --draft --base main \
  --head factory/QUIZ-123 --title "QUIZ-123: approved summary" \
  --body-file /workspace/pr-body.md
```

Confirm the commit tree/parent match the reviewed tree/base, the checkout is
clean, and the returned PR's repository/base/head SHA/draft state are correct.
Do not publish on a mismatch or existing branch/PR. On an uncertain push or
PR creation, reconcile the remote state before retrying; do not duplicate,
amend, force push, approve or merge. The host operator records the verified
publication event in Jira and leaves the ticket in Security review.

The token cannot update workflows with these permissions. If a patch includes
workflow changes, stop and escalate rather than broadening the credential.
Revoke the token after publication; stopping containers preserves credentials
and work. `sandbox-delete` removes publication volumes as well as engineering
volumes, so export needed work first.

### Required signed commits

The fine-grained token authenticates Git transport and PR API requests; it
does not sign commits. If branch rules require verified signed commits,
configure a separate signing identity inside the publication container and
replace the example `git commit` with `git commit -S`. Register its public
signing key with the appropriate GitHub account and use the matching verified
author/committer email. Keep the private key out of engineering containers,
patches, images and the repository. A signing key is not provisioned by this
setup, and token permissions must not be broadened to bypass signing rules.

Verify the commit's signature locally and its verified status on GitHub before
considering publication evidence complete. An unsigned commit can be created
locally, but a protected branch may reject it. Use a new signed commit when
needed; do not silently amend or force-push an already published revision.
Publisher volume storage is readable by privileged Docker administrators,
including any software signing key you deliberately place there.

## Boundaries and network policy

- Non-root agent; read-only container image and `.github` policy snapshot;
  only named workspace/home volumes and bounded temporary storage are writable.
- No host checkout bind mount, host network, published ports, Docker socket,
  privilege escalation or Linux capabilities. Resource limits constrain memory,
  CPU and process count, not named-volume disk consumption.
- The agent joins only an internal Docker network. Only the separate Squid
  proxy has an external network. Isolated gateway mode removes the bridge's
  host IP, unlike a default internal bridge. Direct internet HTTPS is tested as blocked.
- The proxy allows HTTPS CONNECT on port 443 only for named GitHub/Copilot
  authentication/model endpoints, npm, PyPI, Kartverket design docs and its font
  CDN. All other destinations, non-TLS ports and private-address targets are
  denied. TLS is not intercepted.
- Domain allowlisting is **not** path/method authorization or a data-loss
  prevention guarantee. GitHub is allowed for authentication; a broadly scoped
  token could permit GitHub writes or data exfiltration there. Least-privilege
  authentication, tool confirmations and operator review are still required.
  Docker containers also share the host kernel; use a dedicated VM for
  adversarial workloads or a stronger isolation requirement.

The allowlist is in `docker/factory/squid.conf`. Do not broaden it automatically
when an endpoint fails. The operator must verify the official endpoint and
approve changes. Git-based dependencies, arbitrary download URLs, browser
downloads, telemetry and third-party MCP services are intentionally unavailable
unless explicitly approved. 
The JIRA MCP is explicitly approved.
`sandbox-check` tests the boundary without
authenticating or making model requests; successful login/model usage must be
verified interactively afterward.

## Stop and cleanup

```sh
make sandbox-stop TICKET=QUIZ-123   # remove containers/network; preserve work
make sandbox-delete TICKET=QUIZ-123 # also delete this ticket's engineering/publication volumes
```

Export work before deletion. This explicitly scoped deletion does not affect
other tickets or the development Compose stack. Resume preserved work with
`sandbox-agent`; never initialize over it. Remove exported temporary patches
after the operator has finished using them.

Official references: [CLI installation](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli),
[authentication](https://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/authenticate-copilot-cli),
[programmatic options](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-programmatic-reference),
[custom-agent tools](https://docs.github.com/en/copilot/reference/custom-agents-configuration),
[Copilot network allowlist](https://docs.github.com/en/copilot/reference/copilot-allowlist-reference).

The [Docker gateway-mode reference](https://docs.docker.com/engine/network/port-publishing/#gateway-modes)
explains why the sandbox uses both an internal network and isolated gateway mode.
