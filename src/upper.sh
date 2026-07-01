#!/bin/sh
# upper.sh — uppercase a string.
#
# Usage:
#   . src/upper.sh
#   upper "Hello, World!"   # -> HELLO, WORLD!

set -u

upper() {
    input="$1"
    printf '%s' "$input" | tr '[:lower:]' '[:upper:]'
}

# Self-tests: run only when this file is executed directly, not sourced.
main() {
    fail=0

    result=$(upper "Hello, World!")
    if [ "$result" != "HELLO, WORLD!" ]; then
        echo "FAIL: upper('Hello, World!') = '$result', expected 'HELLO, WORLD!'" >&2
        fail=1
    fi

    result=$(upper "already upper AND lower123")
    if [ "$result" != "ALREADY UPPER AND LOWER123" ]; then
        echo "FAIL: upper('already upper AND lower123') = '$result', expected 'ALREADY UPPER AND LOWER123'" >&2
        fail=1
    fi

    if [ "$fail" -eq 0 ]; then
        echo "All upper self-tests passed."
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
