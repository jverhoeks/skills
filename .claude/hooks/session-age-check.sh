#!/usr/bin/env bash
# SessionStart hook: warn when the current session's transcript is getting long.
#
# Reads the SessionStart JSON payload from stdin. The payload includes at least:
#   { "session_id": "...", "transcript_path": "/abs/path/to/transcript.jsonl",
#     "cwd": "...", "hook_event_name": "SessionStart", "source": "startup|resume|..." }
#
# Counts turns (lines) in the transcript. If it exceeds THRESHOLD, prints a warning
# to stderr. Otherwise prints nothing. Informational only — always exit 0.

set -u

THRESHOLD=150

payload="$(cat 2>/dev/null || true)"

# Extract a top-level string field from the JSON payload (jq → python3 → grep).
# The grep fallback is JSON-escape-unaware (best-effort); safe here because $key is
# always a hardcoded literal and a bad parse just yields the silent exit-0 path.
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

transcript_path="$(extract_field transcript_path)"

if [ -n "$transcript_path" ] && [ -f "$transcript_path" ]; then
  turns="$(wc -l < "$transcript_path" 2>/dev/null | tr -d ' ')"
  if [ -n "${turns:-}" ] && [ "$turns" -gt "$THRESHOLD" ] 2>/dev/null; then
    echo "This session has passed 150 turns — consider wrapping up and starting a fresh session to avoid cache-read cost from context accumulation." >&2
  fi
fi

exit 0
