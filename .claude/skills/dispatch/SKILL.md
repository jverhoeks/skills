---
name: dispatch
description: Automatically invoked for any substantive work request (build, audit, feature design, ticket, or security review). Classifies the task and delegates to the correct subagent instead of doing the work directly in the main session.
---
Classify the incoming request and delegate via the Task/Agent tool using these rules, in priority order:

1. Mentions security, vulnerability, exploit, auth bypass, injection, or a CVE → delegate to security-auditor. This rule overrides all others even if the request also mentions build/ticket work.
2. Independent build or implementation work, especially naming multiple modules/files that don't overlap → delegate to build-worker, spawning one instance per independent unit in parallel.
3. Contains audit, review, compliance check, or "find issues in" → delegate to audit-worker, spawning one instance per scope in parallel.
4. Architecture, design tradeoffs, "should we", "how should we structure" → delegate to feature-architect (single instance, no parallelization).
5. Everything else that's a well-scoped, bounded task → delegate to ticket-solver.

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
