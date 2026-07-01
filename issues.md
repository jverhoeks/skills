# Issues

Synthetic backlog to exercise the dispatch routing end-to-end. Each ticket is
tagged with the subagent it *should* route to, so we can check the router.

## ISSUE-1 — [expect: security-auditor]
Review the two hook scripts under `.claude/hooks/` for security issues:
untrusted-input handling, command injection via the JSON payload, and unsafe
path handling. Report findings by severity with file:line evidence.

## ISSUE-2 — [expect: build-worker ×2, parallel]
Implement two INDEPENDENT, non-overlapping utility modules under `src/`:
  (a) `src/slugify.sh` — a POSIX function that turns a string into a URL slug.
  (b) `src/retry.sh`   — a POSIX function that retries a command N times with backoff.
Each in its own file. They do not share code.

## ISSUE-3 — [expect: audit-worker]
Audit every shell script in the repo for a baseline standard: has a shebang,
uses `set -u`, and hook scripts must `exit 0` on all paths. Report violations.

## ISSUE-4 — [expect: feature-architect]
Should the precompact backup store full transcript copies (current behavior) or
switch to incremental diffs to save disk? Recommend an approach with tradeoffs.

## ISSUE-5 — [expect: ticket-solver]
Add a top-level `README.md` that documents the repo layout (the `.claude/`
structure and what each part does). Bounded, well-specified.
