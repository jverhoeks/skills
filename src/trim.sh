#!/bin/sh
# trim.sh — strip leading and trailing whitespace from a string.
#
# Usage:
#   . src/trim.sh
#   trim "  hello world  "   # -> hello world

set -u

trim() {
    input="$1"
    printf '%s' "$input" | sed -e 's/^[[:space:]]*//' -e 's/[[:space:]]*$//'
}

# Self-tests: run only when this file is executed directly, not sourced.
main() {
    fail=0

    result=$(trim "  hello world  ")
    if [ "$result" != "hello world" ]; then
        echo "FAIL: trim('  hello world  ') = '$result', expected 'hello world'" >&2
        fail=1
    fi

    result=$(trim "no-trim-needed")
    if [ "$result" != "no-trim-needed" ]; then
        echo "FAIL: trim('no-trim-needed') = '$result', expected 'no-trim-needed'" >&2
        fail=1
    fi

    if [ "$fail" -eq 0 ]; then
        echo "All trim self-tests passed."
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
