# Task routing

The main session should delegate substantive work via the **dispatch** skill rather than doing it directly. Dispatch classifies each request and routes it to one of five subagents:

| Subagent | When to use | Model | Parallel? |
|----------|-------------|-------|-----------|
| **security-auditor** | Security review, exploit-surface analysis, anything cyber/security-flavored (vulnerability, exploit, auth bypass, injection, CVE). Highest priority — wins even if the request also mentions build/ticket work. Read-only. | Opus (always) | No |
| **build-worker** | Independent build/implementation work, especially multiple non-overlapping modules/files. | Sonnet | Yes — one per independent unit |
| **audit-worker** | Audit, review, compliance check, or "find issues in" a scoped area. | Sonnet | Yes — one per scope |
| **feature-architect** | Architecture and design decisions, tradeoff analysis, brainstorming ("should we", "how should we structure"). | Opus | No — single coherent thread |
| **ticket-solver** | Everything else that's a well-scoped, bounded task. | Sonnet | No |

Routing precedence: security → independent build → audit/review → architecture → ticket-solver (catch-all).

**The main session should delegate substantive work via the dispatch skill rather than doing it directly.** This keeps the main session's context window small and avoids frequent auto-compaction.

## Delegation safety

- **Notify/ask on override.** These routing rules override the default of working directly in the main session. If following them would conflict with an explicit instruction you just gave — or the routing is genuinely ambiguous — the session will surface that and ask before delegating, rather than overriding your intent silently.
- **Isolation & commit hygiene.** Parallel build/audit workers must be spawned with the Agent tool's explicit `isolation: "worktree"` argument (the frontmatter `isolation` field was observed not to take effect), and each worker commits only the files it created. Read-only reviewers (security-auditor) never write or commit.
- **Optional peer channel.** Parallel build/audit workers can message each other via `SendMessage` for advisory coordination (claim scope, share a finding). It is opt-in and fire-and-forget — never blocking, never authoritative; the orchestrator still owns coordination and final dedup/merge-back.
