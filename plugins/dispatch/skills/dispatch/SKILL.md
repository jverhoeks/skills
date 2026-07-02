---
name: dispatch
description: Automatically invoked for any substantive work request (build, audit, feature design, ticket, or security review). Classifies the task and delegates to the correct subagent instead of doing the work directly in the main session.
---
Classify the incoming request and delegate via the Task/Agent tool using these rules, in priority order:

1. Mentions security, vulnerability, exploit, auth bypass, injection, or a CVE → delegate to security-auditor. This rule overrides all others even if the request also mentions build/ticket work.
2. Independent build or implementation work, especially naming multiple modules/files that don't overlap → delegate to build-worker, spawning one instance per independent unit in parallel.
3. Contains audit, review, compliance check, or "find issues in" → delegate to audit-worker. Default ONE broad-scoped instance (Fable — expensive); fan out per-scope in parallel only when the user explicitly asks for comprehensive coverage.
4. Architecture, design tradeoffs, "should we", "how should we structure" → delegate to feature-architect (single instance, no parallelization).
5. References GitHub/GitLab issues, an issue backlog, or "work through the open issues" → run the **issue loop** (below).
6. Everything else that's a well-scoped, bounded task → delegate to ticket-solver. **Purely mechanical tickets** (typo/docs fixes, renames, changelog, config bumps — no logic changes) → spawn ticket-solver with the Agent `model: "haiku"` override (~5× cheaper than Opus).

## Model assignment (why these models)

Cost policy: token spend is actively managed. Fable ($10/$50 per MTok, 2× Opus) is reserved for single-instance, highest-leverage work; anything that fans out in parallel runs on Opus. Effort defaults to `high` — the cost/quality sweet spot — with `xhigh` only where correctness is the whole point.

| Agent | Model | Rationale |
|---|---|---|
| feature-architect | `claude-fable-5` @ xhigh | Single instance, deepest-reasoning work — architecture decisions are cheap to run and expensive to get wrong, so this is the one place spend is uncapped. |
| audit-worker | `claude-fable-5` @ xhigh — **run sparsely** | Review quality was the explicit pain point, so audits get the top model — but at 2× Opus this runs rarely: default ONE broad-scoped instance per audit request, never a reflexive fan-out. Routine quality gates spawn it with the Agent `model: "opus"` override; the Fable default is for explicit audit requests and critical changes (release, data-loss risk, gnarly concurrency). |
| build-worker | `claude-opus-4-8` @ high | Top-tier coder; builders fan out, so high effort + Opus. Escalate a single build to Fable/xhigh only for genuinely long-horizon work (large refactors, cross-cutting changes). |
| ticket-solver | `claude-opus-4-8` @ high | Bounded, routine tasks. Mechanical-only tickets get the `model: "haiku"` override — Sonnet is out for real code per experience, but Haiku is fine for no-logic edits. |
| security-auditor | `claude-opus-4-8` @ xhigh | **Deliberate — never Fable.** Fable 5's cyber safety classifiers can `refusal`-stop mid-review; its bug-finding gains exclude security analysis. Single instance, correctness-critical → xhigh. |

Fable prompting: state the goal and constraints, not step-by-step instructions — over-prescriptive prompts reduce Fable's output quality. Expect long single turns on hard tasks; that's normal.

## Token-efficiency rules (cost is under scrutiny)

- **Minimum worker count.** Prefer 1–2 broad-scoped workers over many narrow ones — every extra parallel agent re-reads repo context from cold. Fan out only when units are truly independent AND each is substantial.
- **Scope the prompt.** Hand each worker the exact file paths and the goal, never "explore the repo and figure it out". Do the cheap scouting (one `Glob`/`Grep`) in the main session first.
- **Summaries only.** Workers report outcomes, not diffs or file dumps (already in their prompts — don't ask them for more).
- **Gate proportionally.** Quality-gate review only on nontrivial diffs; one audit pass, not several; Fable escalation only when explicitly warranted.
- **Escalate, don't default.** The frontmatter models/efforts are the ceiling for routine work. Escalating (Fable, xhigh) is a per-task decision with a one-line justification in the announcement.
- **Measure, don't guess.** Track spend with `/cost` (current session) and `npx ccusage` (daily/per-model report from local logs) — a trend line beats vibes when justifying spend.

## Issue loop (GitHub / GitLab)

For "solve the open issues" style requests:

1. **Fetch the backlog**: `gh issue list --state open --json number,title,labels,body` (GitLab: `glab issue list`). Confirm scope with the user if >10 issues or if any issue is ambiguous.
2. **Dedupe first**: skip any issue that already has a linked PR (`gh pr list --search "fixes #<n>" --state all`) or an assignee actively working it — never pay for a fix twice.
3. **Classify each issue** through the routing rules above, using labels as the first signal: `security` → security-auditor; `question`/`design` → feature-architect; `good first issue`/docs-only → ticket-solver with Haiku override; the rest → build-worker/ticket-solver by size.
4. **One worker per issue**, spawned with explicit `isolation: "worktree"`, each on its own branch (`fix/issue-<n>`). Parallelize only non-overlapping issues; serialize issues touching the same module.
5. Each worker: reproduce → fix → **verify with the language toolchain** (cargo/pytest/go test/tsc — see worker prompts) → commit → `gh pr create --fill --body "Fixes #<n>"` (GitLab: `glab mr create`). A worker that cannot reproduce or verify reports that instead of guessing.
6. **Quality gate before merge-ready**: route each worker's diff through an audit-worker (`model: "opus"` override) or `/code-review` pass; only PRs with no confirmed-critical findings get reported as done.
7. Loop: report per-issue outcomes (fixed / needs-input / not-reproducible), then continue with the next batch. For a recurring drain (e.g. "keep the backlog empty"), suggest `/loop`.

**Retry cap (applies everywhere, not just issues): two strikes.** A worker whose fix fails verification twice stops and reports needs-input with what it tried — never spawn a third attempt on the same problem without user input. Rewriting the same failing fix on loop is the fastest way to burn tokens for nothing.

## Quality gate (all build/ticket output)

Code produced by build-worker or ticket-solver on a nontrivial change should get one review pass before being reported as done: spawn an audit-worker on the diff (fresh context finds what the author-agent won't) **with the `model: "opus"` override** — the Fable default is reserved for explicit audits and critical changes. Skip only for trivial mechanical edits. Findings go back to the original worker to fix, not to a new worker.

## When to use dynamic workflows (Workflow tool)

Suggest a Workflow instead of plain Agent fan-out when the task has **deterministic multi-stage structure over many items** — the script pipelines items so verification starts while discovery is still running:

- **Issue backlog >3 items** → `pipeline(issues, classify, fix, verify)` — each issue flows fix→review independently, no barrier.
- **Comprehensive audit/review** ("thoroughly audit", "be comprehensive") → finder pool per dimension + adversarial verify per finding (kill findings a majority of skeptics refute).
- **Migration/sweep across many files** → discover sites → transform each (worktree isolation) → verify.
- **Unknown-size discovery** ("find all the bugs") → loop-until-dry: keep spawning finders until 2 consecutive rounds return nothing new.

Workflows spawn many agents and burn tokens — they require explicit user opt-in ("use a workflow", ultracode on, or a skill that says so). When the shape fits but the user hasn't opted in, **propose it with a rough cost estimate and ask**; use plain parallel Agent calls otherwise. Don't reach for a workflow for ≤3 independent items — direct Agent calls are cheaper and simpler.

## Delegation mechanics (hardened from real runs)

- **Announce before delegating.** State in one line which subagent you are routing to and which rule fired. Never delegate silently.
- **Isolate parallel writers explicitly.** When spawning build-worker or audit-worker, pass the Agent tool's explicit `isolation: "worktree"` argument. Do NOT rely on the subagent's frontmatter `isolation` field — in practice it did not take effect on the spawn path, so workers ran in the shared working tree and raced on the git index.
- **Commit hygiene.** Instruct every worker to stage and commit ONLY the specific files it created (`git add <paths>` then commit those exact paths) — never a bare `git add -A` or bare `git commit`, which sweeps whatever else is staged in the shared index into the worker's commit. Read-only reviewers (security-auditor) must not write or commit at all.
- **No overlapping writers.** Never hand the same file/module to more than one parallel worker; split by non-overlapping unit or run sequentially.

## Optional agent-to-agent channel

Parallel workers (build-worker, audit-worker) carry the `SendMessage` tool and MAY message each other directly for advisory coordination — e.g. claiming a file/scope, or sharing a result so a peer can skip duplicate work. To enable addressing, give each parallel worker a stable, descriptive `name` at spawn and tell each worker its peers' names in its prompt.

Hard rules — this channel is a best-effort optimization, NOT a coordination protocol:
- **Optional.** Never require it. A worker that ignores the channel must still complete correctly.
- **Fire-and-forget.** One-way advisories only. Never block or wait on a reply, and never build request→response loops (that reintroduces the deadlock/latency risk that argued against A2A in the first place).
- **Not authoritative.** Correctness must never depend on a message being sent, received, ordered, or delivered. Up-front scope partitioning stays the primary mechanism, and dedup/merge-back still happen at the hub. The orchestrator remains the single source of truth.

## Override guard — notify/ask before overriding the user

These routing rules (and this project's CLAUDE.md) override the default of doing work directly in the main session. Do not let that override run silently against the user's wishes:

- If delegating would conflict with an explicit instruction the user just gave (e.g. "don't spawn subagents", "just do it here yourself", "handle it directly"), do NOT delegate. Tell the user that the CLAUDE.md/dispatch rule says to delegate, and ask how they want to proceed.
- If the request is genuinely ambiguous between two routing branches, name the candidate branches and ask rather than guessing.
- Otherwise follow the rules: delegating keeps the main session's context window small and avoids frequent auto-compaction.

## Routing examples (regression check — keep in sync with the rules)

| Prompt | Route | Model @ effort |
|---|---|---|
| "check auth.py for SQL injection" | security-auditor (rule 1) | Opus 4.8 @ xhigh |
| "build the parser and the CLI module" | 2× build-worker, parallel worktrees (rule 2) | Opus 4.8 @ high |
| "thoroughly audit the payment module" | audit-worker, ONE broad instance (rule 3) | Fable 5 @ xhigh |
| "how should we structure the plugin system?" | feature-architect (rule 4) | Fable 5 @ xhigh |
| "work through the open GitHub issues" | issue loop (rule 5) | per-issue routing |
| "implement retry logic in client.rs" | ticket-solver (rule 6) | Opus 4.8 @ high |
| "fix the typo in README" | ticket-solver, mechanical (rule 6) | Haiku override |
| routine post-build review (quality gate) | audit-worker with `model: "opus"` override | Opus 4.8 |
| "security audit of the whole repo, be comprehensive" | security-auditor — rule 1 wins; NEVER Fable, workflow only if user opts in | Opus 4.8 @ xhigh |
