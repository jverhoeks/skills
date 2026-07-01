#!/bin/sh
# repeat.sh — print a string repeated n times.
#
# Usage:
#   . src/repeat.sh
#   str_repeat "ab" 3   # -> ababab
# (named str_repeat, not `repeat`, because `repeat` is a reserved word in zsh and
#  would break sourcing this file into an interactive zsh shell.)

set -u

str_repeat() {
    str="$1"
    n="$2"
    out=""
    i=0
    while [ "$i" -lt "$n" ]; do
        out="$out$str"
        i=$((i + 1))
    done
    printf '%s' "$out"
}

# Self-tests: run only when this file is executed directly, not sourced.
main() {
    fail=0

    result=$(str_repeat "ab" 3)
    if [ "$result" != "ababab" ]; then
        echo "FAIL: str_repeat('ab', 3) = '$result', expected 'ababab'" >&2
        fail=1
    fi

    result=$(str_repeat "x" 0)
    if [ "$result" != "" ]; then
        echo "FAIL: str_repeat('x', 0) = '$result', expected ''" >&2
        fail=1
    fi

    if [ "$fail" -eq 0 ]; then
        echo "All repeat self-tests passed."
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
