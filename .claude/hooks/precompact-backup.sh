#!/usr/bin/env bash
# PreCompact hook: back up the current transcript before Claude Code compacts it.
#
# Reads the PreCompact JSON payload from stdin. The payload includes at least:
#   { "session_id": "...", "transcript_path": "/abs/path/to/transcript.jsonl",
#     "cwd": "...", "hook_event_name": "PreCompact", "trigger": "auto|manual", ... }
#
# Contract: NEVER block or fail compaction. Always exit 0. On any failure, print a
# warning to stderr and keep going. Retains only the most recent MAX_BACKUPS files.

set -u

MAX_BACKUPS=50
# Also cap total backup-dir size so a few huge transcripts can't blow the budget.
MAX_TOTAL_BYTES=$((50 * 1024 * 1024))   # 50 MiB
# Anchor to the project dir when Claude Code provides it; else fall back to CWD.
PROJECT_DIR="${CLAUDE_PROJECT_DIR:-$PWD}"
BACKUP_DIR="$PROJECT_DIR/.claude/backups/precompact"
# A transcript we back up must resolve under one of these roots — defense-in-depth
# against a malicious/typo'd transcript_path pointing at an arbitrary file. Claude
# Code stores transcripts under ~/.claude; PROJECT_DIR is allowed for local/testing.
ALLOWED_ROOTS=("$PROJECT_DIR" "$HOME/.claude")

payload="$(cat 2>/dev/null || true)"

# Extract a top-level string field from the JSON payload. Prefers jq, then python3,
# then a best-effort grep/sed fallback so the hook has no hard dependency.
# NOTE: the grep fallback is JSON-escape-unaware (does not decode \" \\ \uXXXX), so an
# escaped value may truncate; it is safe here only because every $key is a hardcoded
# literal (no regex-injection surface) and a bad parse degrades to the exit-0 branch.
extract_field() {
  local key="$1"
  if command -v jq >/dev/null 2>&1; then
    printf '%s' "$payload" | jq -r --arg k "$key" '.[$k] // empty' 2>/dev/null
  elif command -v python3 >/dev/null 2>&1; then
    printf '%s' "$payload" | KEY="$key" python3 -c 'import os,sys,json
try:
    d=json.load(sys.stdin)
    v=d.get(os.environ["KEY"],"")
    sys.stdout.write("" if v is None else str(v))
except Exception:
    pass' 2>/dev/null
  else
    printf '%s' "$payload" \
      | grep -o "\"$key\"[[:space:]]*:[[:space:]]*\"[^\"]*\"" \
      | head -n1 \
      | sed -E 's/.*:[[:space:]]*"([^"]*)"/\1/'
  fi
}

# Canonicalize a path (resolving symlinks like macOS /var -> /private/var) when
# realpath is available; otherwise echo it unchanged. Best-effort, never fails.
canon_path() {
  if command -v realpath >/dev/null 2>&1; then
    realpath -- "$1" 2>/dev/null || printf '%s' "$1"
  else
    printf '%s' "$1"
  fi
}

# Return 0 iff $1 resolves to a path under one of ALLOWED_ROOTS with no traversal.
# BOTH sides are canonicalized so a symlinked root prefix can't cause false rejects.
# Fail-safe: if realpath is unavailable we still reject any path containing "..".
# Never affects exit status — the caller degrades gracefully.
path_under_allowed_root() {
  local p resolved root rroot
  resolved="$(canon_path "$1")"
  case "$resolved" in
    *..*) return 1 ;;
  esac
  for root in "${ALLOWED_ROOTS[@]}"; do
    [ -n "$root" ] || continue
    rroot="$(canon_path "$root")"
    case "$resolved" in
      "$rroot"/*|"$rroot") return 0 ;;
    esac
  done
  return 1
}

transcript_path="$(extract_field transcript_path)"
session_id="$(extract_field session_id)"

ts="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo unknown)"

if ! mkdir -p "$BACKUP_DIR" 2>/dev/null; then
  echo "precompact-backup: WARNING could not create $BACKUP_DIR — skipping backup" >&2
  exit 0
fi

# Sanitize session_id before it becomes part of a filename: strip anything that
# isn't [A-Za-z0-9_-] so it cannot inject path separators or "../" into dest.
label="${session_id:-session}"
label="${label//[^A-Za-z0-9_-]/_}"
[ -n "$label" ] || label="session"
dest="$BACKUP_DIR/transcript-${label}-${ts}.jsonl"

if [ -n "$transcript_path" ] && [ -f "$transcript_path" ] && path_under_allowed_root "$transcript_path"; then
  # Compress when gzip is available (JSONL compresses ~5-10x); each backup stays
  # independently restorable. Fall back to a plain copy when gzip is missing.
  if command -v gzip >/dev/null 2>&1; then
    dest="$dest.gz"
    if ! gzip -c -- "$transcript_path" > "$dest" 2>/dev/null; then
      echo "precompact-backup: WARNING failed to compress transcript to $dest" >&2
      rm -f "$dest" 2>/dev/null
      exit 0
    fi
  elif ! cp "$transcript_path" "$dest" 2>/dev/null; then
    echo "precompact-backup: WARNING failed to copy transcript to $dest" >&2
    exit 0
  fi
else
  echo "precompact-backup: WARNING transcript missing, unreadable, or outside allowed roots (path='${transcript_path}') — nothing backed up" >&2
  exit 0
fi

# Prune 1 (count): keep only the MAX_BACKUPS most recent backups. The glob matches
# both plain (.jsonl) and compressed (.jsonl.gz) backups.
count="$(ls -1t "$BACKUP_DIR"/transcript-*.jsonl* 2>/dev/null | wc -l | tr -d ' ')"
if [ "${count:-0}" -gt "$MAX_BACKUPS" ]; then
  ls -1t "$BACKUP_DIR"/transcript-*.jsonl* 2>/dev/null \
    | tail -n +"$((MAX_BACKUPS + 1))" \
    | while IFS= read -r old; do
        rm -f "$old" 2>/dev/null \
          || echo "precompact-backup: WARNING failed to prune $old" >&2
      done
fi

# Prune 2 (size): delete oldest backups until the dir is under MAX_TOTAL_BYTES, so a
# handful of large transcripts can't grow the backup dir without bound.
total_backup_bytes() {
  local sum=0 f sz
  for f in "$BACKUP_DIR"/transcript-*.jsonl*; do
    [ -f "$f" ] || continue
    sz="$(wc -c < "$f" 2>/dev/null || echo 0)"
    sum=$((sum + sz))
  done
  echo "$sum"
}
while [ "$(total_backup_bytes)" -gt "$MAX_TOTAL_BYTES" ]; do
  oldest="$(ls -1tr "$BACKUP_DIR"/transcript-*.jsonl* 2>/dev/null | head -n1)"
  [ -n "$oldest" ] || break
  rm -f "$oldest" 2>/dev/null \
    || { echo "precompact-backup: WARNING failed size-prune $oldest" >&2; break; }
done

exit 0
