#!/bin/sh
# slugify.sh — turn a string into a URL slug.
#
# Usage:
#   . src/slugify.sh
#   slugify "Hello, World!"   # -> hello-world

set -u

slugify() {
    input="$1"
    printf '%s' "$input" \
        | tr '[:upper:]' '[:lower:]' \
        | sed -e 's/[^a-z0-9]/-/g' -e 's/-\{2,\}/-/g' -e 's/^-*//' -e 's/-*$//'
}

# Self-tests: run only when this file is executed directly, not sourced.
main() {
    fail=0

    result=$(slugify "Hello, World!")
    if [ "$result" != "hello-world" ]; then
        echo "FAIL: slugify('Hello, World!') = '$result', expected 'hello-world'" >&2
        fail=1
    fi

    result=$(slugify "  --Leading and Trailing--  ")
    if [ "$result" != "leading-and-trailing" ]; then
        echo "FAIL: slugify('  --Leading and Trailing--  ') = '$result', expected 'leading-and-trailing'" >&2
        fail=1
    fi

    if [ "$fail" -eq 0 ]; then
        echo "All slugify self-tests passed."
    fi

    return "$fail"
}

# Run self-tests only when this file is executed directly, not when sourced.
# Portable across sh (dash), bash, and zsh.
_run_main=0
if [ -n "${ZSH_VERSION:-}" ]; then
    # zsh sets ZSH_EVAL_CONTEXT to '...:file' when the file is sourced.
    case "${ZSH_EVAL_CONTEXT:-}" in
        *:file*) _run_main=0 ;;
        *)       _run_main=1 ;;
    esac
elif [ -n "${BASH_VERSION:-}" ]; then
    # bash: BASH_SOURCE[0] equals $0 only on direct execution.
    # eval hides the bash-only array syntax from other shells' parsers.
    eval '[ "${BASH_SOURCE[0]}" = "$0" ] && _run_main=1'
else
    # POSIX sh (dash): when sourced, $0 stays the caller's; on direct
    # execution $0 is this script, whose basename ends in .sh.
    case "${0##*/}" in
        *.sh) _run_main=1 ;;
    esac
fi
if [ "$_run_main" -eq 1 ]; then
    main
fi
