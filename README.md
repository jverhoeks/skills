# Dispatch — a multi-agent task-routing framework for Claude Code

A small, opinionated Claude Code setup that keeps your **main session lean** by routing
substantive work to specialized subagents, backing up transcripts before compaction, and
warning when a session grows expensive.

## Why this exists

A long Claude Code session accumulates a large context that is **re-read on every turn**
(and re-paid at full price whenever the prompt cache's ~5-minute TTL lapses). The single
biggest lever against that cost is to **not do heavy work in the main session**. Instead,
the main session *classifies* each request and hands it to a subagent. The subagent burns
its own context and returns only a short summary — so the expensive thinking, file reads,
and tool output never bloat the main thread.

That's the whole idea: **the orchestrator routes; the workers do.**

## What's in the box

| Component | Path | Role |
|-----------|------|------|
| **dispatch skill** | `plugins/dispatch/skills/dispatch/SKILL.md` | Classifies each request and delegates to the right subagent |
| **5 subagents** | `plugins/dispatch/agents/*.md` | The workers (see table below) |
| **PreCompact hook** | `plugins/dispatch/hooks/precompact-backup.sh` | Backs up the transcript before compaction (gzip, count + size caps, path-sanitized) |
| **SessionStart hook** | `plugins/dispatch/hooks/session-age-check.sh` | Warns once a session passes 150 turns |
| **plugin hooks wiring** | `plugins/dispatch/hooks/hooks.json` | Declares both hooks for the plugin (via `${CLAUDE_PLUGIN_ROOT}`) |
| **plugin manifest** | `plugins/dispatch/.claude-plugin/plugin.json` | Plugin metadata |
| **marketplace** | `.claude-plugin/marketplace.json` | Lists the plugin for marketplace install |
| **CLAUDE.md** | `CLAUDE.md` | Routing reference (installed into projects by `--local`) |

### The five subagents

| Subagent | Handles | Model | Parallel? |
|----------|---------|-------|-----------|
| **security-auditor** | Anything security-flavored (vuln, exploit, auth bypass, injection, CVE). Highest priority. Read-only. | Opus | No |
| **build-worker** | Independent build/implementation work | Sonnet | Yes — one per independent unit |
| **audit-worker** | Audit / review / "find issues in" a scoped area | Sonnet | Yes — one per scope |
| **feature-architect** | Architecture & design tradeoffs ("should we…") | Opus | No — single coherent thread |
| **ticket-solver** | Bounded, well-specified catch-all tasks | Sonnet | No |

Routing precedence: **security → independent build → audit → architecture → ticket-solver**.

## Install

### As a plugin (marketplace) — recommended

Enabling the plugin registers the agents, skill, and hooks automatically — no file copying, no `settings.json` edits:

```
/plugin marketplace add <your-org>/<this-repo>
/plugin install dispatch@dispatch-marketplace
```

Then restart (or start a new session). The plugin ships its hooks via `hooks/hooks.json` (referenced with `${CLAUDE_PLUGIN_ROOT}`), so they activate on enable. Plugins can't set env vars, but that's a non-issue here — every agent pins its own `model:` in frontmatter, so the old `CLAUDE_CODE_SUBAGENT_MODEL` fallback isn't needed.

### With install.sh (manual / offline / vendoring)

```bash
# Global — installs into ${CLAUDE_CONFIG_DIR:-$HOME/.claude}
./install.sh --global

# Local — installs into <project>/.claude and copies the routing CLAUDE.md
./install.sh --local /path/to/your/project

./install.sh --help
```

The installer is **non-destructive**:
- component files (agents, dispatch skill, hooks) are skipped if identical, and an existing file that *differs* is backed up to `<file>.bak.<timestamp>` before the new version is written — nothing is silently lost;
- **merges** the hooks + env into any existing `settings.json` (never clobbers your keys — needs `jq` to merge; falls back to printing the snippet);
- never overwrites an existing `CLAUDE.md`;
- rewrites hook paths per scope (absolute for `--global`, `$CLAUDE_PROJECT_DIR`-relative for `--local`);
- **refuses to install into its own source directory** (so you can't accidentally overwrite the framework with itself).

Restart Claude Code (or start a fresh session) afterward so the hooks and `settings.json` take effect. Agents and the skill hot-load.

## How delegation stays safe

- **Worktree isolation for parallel writers.** Spawn build/audit workers with the Agent tool's explicit `isolation: "worktree"` argument so they each get an isolated checkout and can't race on the shared git index. (The frontmatter `isolation` field is inert on the Task-spawn path — it must be passed at spawn.)
- **Commit hygiene.** Each worker commits only the files it created — never a bare `git add -A` / `git commit`.
- **Merge-back is the orchestrator's job.** After parallel workers finish on their branches, the main session merges them back.
- **Optional peer channel.** build/audit workers may `SendMessage` a named sibling for *advisory* coordination (claim scope, share a finding). It is opt-in and fire-and-forget — never blocking, never required for correctness.

## Example prompts

### ✅ Good — plays to the router's strengths

```
Build three independent helpers, each in its own file: src/slugify.sh,
src/retry.sh, and src/pad.sh.
```
→ fans out to **three parallel build-workers** in isolated worktrees.

```
Review the login flow and token handling for auth-bypass and injection issues.
```
→ **security-auditor** (read-only, Opus). Security wins even if the task also sounds like a build.

```
Should we store backups as full copies or incremental diffs? Give tradeoffs.
```
→ **feature-architect** — a single, coherent design thread.

```
Audit these four services for error-handling gaps: billing, auth, search, notifications.
```
→ **four audit-workers**, one per (disjoint) service; the main session combines findings.

```
Fix the off-by-one in src/paginate.ts:42.
```
→ **ticket-solver** — small, bounded, well-specified.

### ❌ Avoid — these fight the design

```
Build the parser in src/parse.ts, and also refactor src/parse.ts for speed.
```
Two workers on the **same file** → they race / clobber. Instead: split by non-overlapping
file, or do it as one sequential task.

```
Security-auditor: find the SQL injection and fix it.
```
The security-auditor is **read-only** — it reports findings + remediation, it doesn't edit.
Route the *fix* separately to a build-worker/ticket-solver.

```
Spawn the workers and have them figure out among themselves who does what.
```
Don't rely on agents to self-organize. **Partition scope up front.** The peer channel is
advisory only; correctness must never depend on a message being delivered.

```
Improve the whole codebase.
```
Too vague to route or scope. Give the router a **bounded, well-specified** unit (a file, a
module, a concrete question) so it can pick the right worker.

```
(hour 3 of the same session) …keep going.
```
Long sessions get expensive (context re-read every turn). When the SessionStart hook warns
past 150 turns, **start a fresh session** — it's the biggest single cost saving.

## The hooks

- **`precompact-backup.sh`** (PreCompact): copies the current transcript to
  `.claude/backups/precompact/` before Claude compacts it. Gzips when possible, keeps the
  50 most recent, caps total size at 50 MiB, sanitizes the session id out of the filename,
  and only backs up transcripts under known-safe roots. Never blocks compaction (always exits 0).
- **`session-age-check.sh`** (SessionStart): prints a one-line warning once the transcript
  passes 150 turns. Informational only.
