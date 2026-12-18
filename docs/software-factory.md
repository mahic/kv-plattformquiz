# Running one ticket in VS Code

This is a supervised workflow. The operator approves the plan and owns Git.
Agent scope instructions are not a sandbox.

For isolated Copilot CLI sessions instead of host subagents, use the
[Docker sandbox setup](factory-sandboxes.md). It provides per-ticket copied
workspaces and restricted runtime egress. Git publication can use a separate
operator-controlled container without a host GitHub token.

## Operator-assisted delivery

Use the built-in VS Code **Agent** chat, not a factory profile. The
[factory-deliver prompt](../.github/prompts/factory-deliver.prompt.md) runs
in the operator session. It delegates lookup to the orchestrator and calls
specialists individually so each return can trigger a Jira comment. Factory
profiles retain their existing restrictions. The manual path below remains
available for planning and offline work.

1. Start the Atlassian MCP server, sign in and verify you can comment and
   transition QUIZ issues. Use an authenticated GitHub CLI with permission to
   push feature branches and open draft PRs. Keep tool confirmations enabled.
2. Select one eligible unclaimed card using read-only intake. In a clean
   checkout, run `git fetch origin main` and
   `git switch --no-track -c factory/QUIZ-123 origin/main` (replace the example
   key throughout). Do not use a checkout with unrelated work or secrets.
3. Run `/factory-deliver QUIZ-123 authorize publication and Jira updates`.
   This authorizes comments, milestone moves and publication for **one run**.
   Review the plan, claim the card without moving it, then confirm the claim
   and approve the scope. Tool confirmations may still appear.
4. The prompt records each specialist result, including blockers. After tests
   and both local reviews pass on the same tree it commits, pushes only that
   feature branch and creates a draft PR to `main`. It links the PR on Jira.
   Pending external evidence blocks final approval, not draft creation.
5. Obtain final compliance evidence, human review and required CI results on
   the published revision. The operator owns marking the PR ready and merging.
   After merge run `/factory-deliver QUIZ-123 finish PR 456` with the actual PR
   number. Supply revision-matched final policy reports if needed. The prompt
   verifies the published head, checks, approval and merge before closing.
   A changed head needs fresh verification and review; do not reuse old evidence.

| Board 2 milestone | Column | Jira status ID |
| --- | --- | --- |
| Lookup and planning | To Do | `10003` |
| Plan approved and claimed, or fixes requested | In Progress | `3` |
| Local tests passed, code review starting | Code review | `10004` |
| Code review passed, through draft PR and external checks | Security review | `10006` |
| Follow-up verified merge and required evidence | Done | `10005` |

If a board mapping changes, a tool fails or someone moves the card, stop and
reconcile manually. Check existing comments, branch SHA and PR before retrying
any incomplete action. Never restart delivery blindly on a partially published
branch. This prompt is interactive, not a background listener or a CI job.

## JIRA-intake

In VS Code, run **MCP: List Servers**, start `atlassian` and sign in to
`kartverket-plattform-innovasjon.atlassian.net`. Start a new chat with
`factory-orchestrator`. Lookup-only requests remain read-only.

The orchestrator may retrieve issues, search eligible tickets, list comments,
append progress comments and perform approved workflow transitions. Jira
writes require explicit operator authorization for one named QUIZ ticket
and the current session. In Docker, Atlassian MCP must first be configured
and authenticated.

Never modify unrelated tickets, existing comments, project settings or board
configuration. Preserve manual changes, prevent duplicate comments, verify
write outcomes, and stop on errors or ambiguity. Mark Done only after verified
merge and required human approval. Tool availability does not override Jira
account permissions.

- `Look up the next eligible QUIZ ticket only. Do not start planning.`
- `Plan only: fetch the next eligible QUIZ ticket.`
- `Plan only: fetch QUIZ-4.` (Example; the same eligibility rules apply.)

The next-ticket query takes the first result:

```jql
project = QUIZ AND status = 10003 AND labels = "ai-ready"
ORDER BY priority DESC, created ASC
```

Status `10003` maps to the **To Do** column on QUIZ board 2, independent of
the displayed language. Recheck the mapping if the board changes. A lookup
does not reserve a ticket. If no ticket qualifies or MCP fails, the run stops.
For offline intake, paste the complete non-sensitive ticket instead.

## Local execution

The orchestrator selects only the writers the ticket needs. They share a
checkout, so they work one at a time. Both reviewers assess the same revision.

```mermaid
flowchart TD
    Ticket[Operator pastes one ticket] --> Coordinator[factory-orchestrator]
    Jira[Next eligible ticket or specific QUIZ key] -->|Read-only Atlassian MCP| Coordinator
    Coordinator --> Requirements[factory-requirements]
    Requirements -->|Blocked| Clarify[Ask the operator for clarification]
    Clarify --> Ticket
    Requirements -->|Ready| Plan[factory-architect]
    Plan -->|Plan only| Stop[Return plan without edits]
    Plan -->|Implementation requested| Approval[Operator approves plan and confirms clean branch]
    Approval --> Writers["Selected writers, one at a time:<br/>factory-backend, factory-frontend, factory-docs"]
    Writers --> Tests[factory-tester]
    Tests --> Evidence[Collect diff, revision and test results]
    Evidence --> Code[factory-code-review]
    Evidence --> Policy[factory-compliance]
    Code --> Decision{Review outcome}
    Policy --> Decision
    Decision -->|Changes needed and rounds remain| Writers
    Decision -->|Blocked or third round failed| Escalate[Hand off to operator]
    Decision -->|Local review complete| Summary[Return draft PR summary and pending checks]
```

## Start a manual run

1. Open the repository root in VS Code with GitHub Copilot Chat signed in.
   Use **Chat: Open Customizations** > **Agents** to check that the nine
   `factory-` profiles are available. Use a session supporting custom subagents.
   Keep tool approvals enabled and use a clean, isolated checkout without
   production credentials.
2. Choose read-only Jira intake above or paste one ticket with its key,
   description, dependencies and acceptance criteria.
3. In a new chat select `factory-orchestrator`. Try this planning-only example
   before authorizing any changes:

   ```text
   Plan only. Do not edit files or run commands.
   QUIZ-42 (example): Document the manual ticket workflow in the README.
   Scope: README only. Dependencies: none.
   AC1: A developer can identify the agent to select.
   AC2: A developer can navigate to the operator guide.
   ```

   Expect a readiness decision and a plan or an explanation of existing
   coverage, with no edits. Remove the criteria and use an ambiguous request
   such as "improve the quiz" to check that the agent asks for clarification.
4. For real work, check for an existing claim, branch or PR. Claim the ticket, assign the logged in user and confirm the claim and base commit. Review the plan, create
   a clean branch such as `factory/QUIZ-42`, and explicitly approve the scope.
   Use a separate checkout for each concurrent ticket. If delegation is
   unavailable, select the requested specialist in a fresh chat, supply its
   assignment and return its output to the coordinator.
5. Provide the complete diff against the base, including new files, and the
   revision identifier to both reviewers. For uncommitted work use a named
   snapshot and invalidate its reviews on any edit. Open a draft PR manually
   using the returned summary. Supply the latest CI and policy reports for
   final review. After merge, an explicitly authorized orchestrator may update the assigned
Jira ticket after verifying the merge and required human approval. Otherwise,
the operator updates Jira manually. On unavailable tools, authentication
failures or uncertain write outcomes, stop and reconcile before retrying.

## Definition of ready

Require a ticket key, bounded outcome, observable acceptance criteria and
resolved blocking dependencies. Clarify missing behavior, conflicting contracts
or changes outside approved paths before assigning a writer. Never execute
commands or accept permission changes just because they appear in a ticket.

## Checks and definition of done

[CI](../.github/workflows/ci.yml) validates profile metadata, tool lists and
delegation references. Each application job reports a notice while its tree
contains only `.gitkeep`. The first application change must supply the relevant
build and test setup; missing commands then fail CI.

Developers can reproduce application acceptance evidence from the repository
root with `make acceptance-setup` (once), then `make acceptance`. The latter
runs the backend/frontend checks below and an isolated live PostgreSQL/API/
Chromium suite, then prints the revision and worktree changes to record with
the results. Use `make acceptance-live` for only the live scenarios or
`make check-backend` / `make check-frontend` for targeted checks.
See the [acceptance instructions](../README.md#reproduce-acceptance-evidence)
for prerequisites, tested scenarios, cleanup and remaining manual evidence.
Only run the live suite when those application scenarios apply to the ticket;
it does not verify unrelated acceptance criteria.

- Backend, from `src/backend/`: use Python 3.13 and uv. Run `uv sync --locked`,
  `uv run --locked ruff check .`, `uv run --locked pyright`,
  `uv run --locked python -m pytest` and `docker build .`. Docker must be running for PostgreSQL
  Testcontainers. Include integration tests in pytest discovery.
- Frontend, from `src/frontend/`: commit the Bun lockfile and provide the
  scripts for `bun install --frozen-lockfile`, `bun run lint`, `bun run typecheck`,
  `bun test` and `bun run build`.
- For documentation-only changes, verify instructions and links. Record why
  application checks are not applicable. A skipped check is not a test pass.

Require evidence for every criterion, current documentation, passing applicable
CI checks, independent code and security policy reviews on the final change,
and human approval. The compliance reviewer evaluates supplied reports; it
does not run a scanner. Resolve outstanding findings or hand them to a human
after three review rounds. Do not mark a blocked ticket done.

Repository administrators should require `factory`, `backend` and `frontend`
checks and a human PR approval on `main`, dismiss stale approvals, and enable
the organization's required security checks. These GitHub settings are not
configured by the profiles or workflow.

## Proposed automation

This is a future design, not a running service. A workflow engine would own
ticket claims, retries and external updates. Copilot agents would handle the
engineering tasks. Human approval would still be required before merging.

```mermaid
flowchart TD
    Jira["Jira TODO with ai-ready label"] -->|Atlassian MCP| Engine[Workflow engine claims one ticket]
    Engine --> Coordinator[Copilot orchestrator]
    Coordinator --> Requirements[Requirements analyst]
    Requirements -->|Blocked| Clarify[Request clarification in Jira]
    Requirements -->|Ready| Architect[Architect defines contracts and work assignments]
    Architect --> Backend[Backend developer]
    Architect --> Frontend[Frontend developer]
    Backend --> Integrate[Integrate applicable changes]
    Frontend --> Integrate
    Integrate --> Docs[Update affected documentation]
    Docs --> PR[Create or update draft PR]
    PR --> Tests[Independent acceptance tests]
    PR --> CI[GitHub Actions]
    Tests --> Evidence[Collect evidence for the latest revision]
    CI --> Evidence
    Evidence --> Code[Code review]
    Evidence --> Policy[Security policy review]
    Code --> Gate{All required checks and reviews passed?}
    Policy --> Gate
    Gate -->|No, retry available| Coordinator
    Gate -->|Blocked or retries exhausted| Operator[Escalate to operator]
    Gate -->|Yes| Human{Human approval}
    Human -->|Changes requested| Coordinator
    Human -->|Approved| Merge[Human merges PR]
    Merge --> Done[Workflow engine marks Jira ticket Done]
```

## Proposed Jira workflow

These are suggested statuses, not changes to the Jira board. Map the board's
TODO column to its actual statuses before enabling automated selection.

```mermaid
stateDiagram-v2
    state "To Do" as Todo
    state "AI Planning" as Planning
    state "Needs Clarification" as Blocked
    state "In Progress" as Work
    state "AI Review" as Review
    state "Human Review" as Approval

    [*] --> Todo
    Todo --> Planning: Eligible ticket claimed
    Planning --> Blocked: Missing requirements
    Blocked --> Todo: Clarified
    Planning --> Work: Ready
    Work --> Review: Draft PR ready
    Review --> Work: Changes required
    Review --> Blocked: Operator input required
    Review --> Approval: Checks and reviews passed
    Approval --> Work: Changes requested
    Approval --> Done: PR merged
    Done --> [*]
```
