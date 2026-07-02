# Task routing

Delegate substantive work via the **dispatch** skill instead of doing it in the main session — keeps context small and cost down. Routing rules, model/effort assignments, cost policy, the GitHub/GitLab issue loop, and token-efficiency rules all live in the dispatch skill (single source of truth — don't duplicate them here).

Quick reference: security → security-auditor (Opus 4.8, read-only, deliberately never Fable) · build → build-worker(s) (Opus 4.8) · audit/review → audit-worker (Fable 5, run sparsely) · architecture → feature-architect (Fable 5 @ xhigh) · issue backlog → issue loop · everything else → ticket-solver (Opus 4.8; Haiku override for mechanical tickets).

## Delegation safety

- **Notify/ask on override.** If delegating conflicts with an explicit instruction just given, or routing is ambiguous, surface it and ask — never override silently.
- **Isolation & commit hygiene.** Parallel writers are spawned with the Agent tool's explicit `isolation: "worktree"` argument and commit only the files they created. Read-only reviewers never write or commit.
