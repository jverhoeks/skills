# jv-skill

This repo exercises a Claude Code **dispatch** setup: a main session that
classifies incoming requests and routes each one to a purpose-built subagent
instead of doing the work itself.

## Repo layout

```
.claude/
  agents/       Subagent definitions (see below)
  skills/
    dispatch/   The routing skill invoked for substantive work requests
  hooks/        Shell scripts hooked into Claude Code lifecycle events
  settings.json Hook wiring and env config
issues.md       Synthetic backlog used to test the dispatch routing
```

## `.claude/skills/dispatch`

`.claude/skills/dispatch/SKILL.md` is auto-invoked for any substantive work
request (build, audit, feature design, ticket, or security review). It
classifies the request and delegates to the matching subagent via the Task
tool, in this priority order:

1. Security, vulnerability, exploit, auth bypass, injection, or CVE mentions
   → `security-auditor` (overrides all other rules).
2. Independent build/implementation work across multiple non-overlapping
   modules or files → `build-worker`, one instance per independent unit, in
   parallel.
3. Audit, review, compliance check, or "find issues in" → `audit-worker`, one
   instance per scope, in parallel.
4. Architecture, design tradeoffs, "should we", "how should we structure" →
   `feature-architect` (single instance, no parallelization).
5. Everything else well-scoped and bounded → `ticket-solver`.

The main session never implements substantive work directly — it always
delegates through one of the five subagents below, to keep its own context
window small and avoid frequent auto-compaction.

## `.claude/agents/`

Each file is a subagent definition (frontmatter: name, description, tools,
model, effort, etc.) plus a system prompt.

| Agent | Purpose | Model | Tools | Notes |
|---|---|---|---|---|
| `security-auditor.md` | Security review / exploit-surface analysis. Always wins routing precedence over build/ticket work. | `claude-opus-4-8` | Read, Grep, Glob | Read-only; reports findings by severity with file:line evidence and remediation. |
| `build-worker.md` | Implements one scoped build task. Spawn multiple in parallel for independent modules. | `claude-sonnet-5` | Read, Write, Edit, Bash | Runs in its own worktree; commits when done. |
| `audit-worker.md` | Audits/reviews a scoped area for compliance, correctness, or code quality. Spawn several in parallel, one per area. | `claude-sonnet-5` | Read, Grep, Glob, Bash | Runs in its own worktree; verifies claims against source. |
| `feature-architect.md` | Architecture and design decisions, tradeoff analysis, brainstorming. Single-threaded, not parallelized. | `claude-opus-4-8` | Read, Grep, Glob, Bash | Owns architectural decisions end to end. |
| `ticket-solver.md` | Bounded, well-specified tickets and routine tasks — the catch-all. | `claude-sonnet-5` | Read, Write, Edit, Bash | Solves the ticket as specified without expanding scope; commits and reports a one-line summary. |

## `.claude/hooks/`

Shell scripts wired into Claude Code lifecycle events via `settings.json`.
Each reads its JSON payload from stdin, extracts fields with a
jq → python3 → grep/sed fallback chain, and always exits 0 so it never
blocks Claude Code.

- `precompact-backup.sh` — runs on `PreCompact`. Copies the current
  transcript file into `.claude/backups/precompact/` before compaction,
  named `transcript-<session_id>-<timestamp>.jsonl`, then prunes old backups
  beyond the 50 most recent (`MAX_BACKUPS`).
- `session-age-check.sh` — runs on `SessionStart`. Counts the lines in the
  current transcript and, if it exceeds 150 turns (`THRESHOLD`), prints a
  warning to stderr suggesting a fresh session to avoid cache-read cost from
  context accumulation. Informational only.

## `.claude/settings.json`

Wires the two hooks above to their lifecycle events (`PreCompact`,
`SessionStart`) and sets `CLAUDE_CODE_SUBAGENT_MODEL=inherit` so subagents
inherit the parent session's model configuration by default.

## `issues.md`

A synthetic backlog of five tickets (ISSUE-1 through ISSUE-5), each tagged
with the subagent it's expected to route to, used to exercise and verify the
dispatch routing end-to-end.
