#!/usr/bin/env bash
# install.sh — install the "dispatch" multi-agent framework into a Claude Code config dir.
#
# Copies the 5 subagents, the dispatch skill, and both hooks (made executable), and
# merges the hooks + env blocks into the target settings.json WITHOUT clobbering existing
# keys. Hook command paths are rewritten to match the target (absolute for --global,
# $CLAUDE_PROJECT_DIR-relative for --local). Refuses to install into its own source dir.

set -euo pipefail

SELF_DIR="$(cd "$(dirname "$0")" && pwd -P)"
SRC="$SELF_DIR/plugins/dispatch"   # canonical component source (also the plugin payload)

die()  { printf 'install: error: %s\n' "$*" >&2; exit 1; }
info() { printf 'install: %s\n' "$*"; }

STAMP="$(date +%Y%m%d-%H%M%S 2>/dev/null || echo backup)"
# Non-destructive copy: skip if identical, back up before replacing if different.
safe_install() {
  local s="$1" d="$2"
  if [ ! -e "$d" ]; then
    cp "$s" "$d"; info "added ${d}"
  elif cmp -s "$s" "$d"; then
    : # identical — leave it alone
  else
    cp "$d" "$d.bak.$STAMP"
    cp "$s" "$d"
    info "updated ${d} (previous version saved as $(basename "$d").bak.$STAMP)"
  fi
}

usage() {
  cat <<'EOF'
install.sh — install the dispatch multi-agent framework into a Claude Code config dir.

Usage:
  ./install.sh --global               Install into ${CLAUDE_CONFIG_DIR:-$HOME/.claude}
  ./install.sh --local <project-dir>  Install into <project-dir>/.claude (and its CLAUDE.md)
  ./install.sh --help                 Show this help

Installs the 5 subagents, the dispatch skill, and both hooks (made executable), and
merges the hooks + env blocks into the target settings.json without clobbering existing
keys. Refuses to install into the framework's own source directory.
EOF
}

MODE=""; PROJECT_ARG=""
case "${1:-}" in
  --global) MODE=global ;;
  --local)  MODE=local; PROJECT_ARG="${2:-}"; [ -n "$PROJECT_ARG" ] || die "--local requires a project directory" ;;
  -h|--help|"") usage; exit 0 ;;
  *) die "unknown option: $1 (use --global, --local <dir>, or --help)" ;;
esac

# Canonicalize a path even when its leaf does not exist yet.
canon() {
  local p="$1" d b
  if [ -d "$p" ]; then (cd "$p" && pwd -P); return; fi
  d=$(dirname "$p"); b=$(basename "$p")
  if [ -d "$d" ]; then printf '%s/%s\n' "$(cd "$d" && pwd -P)" "$b"; else printf '%s\n' "$p"; fi
}

[ -d "$SRC" ] || die "source .claude not found next to install.sh ($SRC)"

# Resolve target config dir (+ project root for --local).
if [ "$MODE" = global ]; then
  TARGET="${CLAUDE_CONFIG_DIR:-$HOME/.claude}"
  PROJECT_ROOT=""
else
  [ -d "$PROJECT_ARG" ] || die "project dir does not exist: $PROJECT_ARG"
  PROJECT_ROOT=$(cd "$PROJECT_ARG" && pwd -P)
  TARGET="$PROJECT_ROOT/.claude"
fi

# SAFETY: refuse to install into the framework's own repo or its plugin source dir
# (would clobber/loop the source we're installing from).
if [ -n "$PROJECT_ROOT" ] && [ "$(canon "$PROJECT_ROOT")" = "$(canon "$SELF_DIR")" ]; then
  die "refusing to install into the framework's own repository ($SELF_DIR)"
fi
if [ "$(canon "$TARGET")" = "$(canon "$SRC")" ]; then
  die "refusing to install into the framework's own source directory ($SRC)"
fi

info "installing framework -> $TARGET"
mkdir -p "$TARGET/agents" "$TARGET/skills/dispatch" "$TARGET/hooks"
for f in "$SRC"/agents/*.md;      do safe_install "$f" "$TARGET/agents/$(basename "$f")"; done
safe_install "$SRC/skills/dispatch/SKILL.md" "$TARGET/skills/dispatch/SKILL.md"
for f in "$SRC"/hooks/*.sh;       do safe_install "$f" "$TARGET/hooks/$(basename "$f")"; done
chmod +x "$TARGET"/hooks/*.sh
info "installed agents, dispatch skill, hooks (unchanged files skipped; differing ones backed up)"

# Hook command paths differ by scope: absolute for global, project-relative for local.
if [ "$MODE" = global ]; then
  PC_CMD="$TARGET/hooks/precompact-backup.sh"
  SA_CMD="$TARGET/hooks/session-age-check.sh"
else
  PC_CMD='$CLAUDE_PROJECT_DIR/.claude/hooks/precompact-backup.sh'
  SA_CMD='$CLAUDE_PROJECT_DIR/.claude/hooks/session-age-check.sh'
fi

# The settings we want present (env cost-ceiling fallback + both hooks).
FRAGMENT=$(cat <<JSON
{
  "env": { "CLAUDE_CODE_SUBAGENT_MODEL": "inherit" },
  "hooks": {
    "PreCompact":   [ { "hooks": [ { "type": "command", "command": "$PC_CMD" } ] } ],
    "SessionStart": [ { "hooks": [ { "type": "command", "command": "$SA_CMD" } ] } ]
  }
}
JSON
)

SETTINGS="$TARGET/settings.json"
if [ ! -f "$SETTINGS" ]; then
  printf '%s\n' "$FRAGMENT" > "$SETTINGS"
  info "wrote $SETTINGS"
elif command -v jq >/dev/null 2>&1; then
  tmp=$(mktemp)
  # Deep-merge: existing keys preserved; our env key + PreCompact/SessionStart hooks win.
  jq -s '.[0] * .[1]' "$SETTINGS" <(printf '%s' "$FRAGMENT") > "$tmp" && mv "$tmp" "$SETTINGS"
  info "merged hooks + env into existing $SETTINGS (existing keys preserved)"
else
  info "WARNING: $SETTINGS exists and jq is not installed — leaving it untouched."
  info "Add the following to it manually:"
  printf '%s\n' "$FRAGMENT" >&2
fi

# CLAUDE.md: only for --local, and never clobber an existing one.
if [ "$MODE" = local ]; then
  if [ -f "$PROJECT_ROOT/CLAUDE.md" ]; then
    info "note: $PROJECT_ROOT/CLAUDE.md exists — NOT overwriting. Merge the 'Task routing' section from $SELF_DIR/CLAUDE.md yourself."
  else
    cp "$SELF_DIR/CLAUDE.md" "$PROJECT_ROOT/CLAUDE.md"
    info "installed CLAUDE.md routing reference into project"
  fi
else
  info "note: --global does not touch your global CLAUDE.md. To enable routing docs globally,"
  info "      copy the 'Task routing' section from $SELF_DIR/CLAUDE.md into $TARGET/CLAUDE.md."
fi

info "done. Restart Claude Code (or start a new session) so hooks + settings take effect."
