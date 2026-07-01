#!/bin/sh
# pad.sh — left-pad a string to a given width.
#
# Usage:
#   . src/pad.sh
#   lpad "hi" 5       # -> "   hi"
#   lpad "hi" 5 "0"   # -> "000hi"

set -u

lpad() {
    str="$1"
    width="$2"
    char="${3:- }"

    len=${#str}
    pad=""
    while [ "$((len + ${#pad}))" -lt "$width" ]; do
        pad="${pad}${char}"
    done

    printf '%s%s' "$pad" "$str"
}

# Self-tests: run only when this file is executed directly, not sourced.
main() {
    fail=0

    result=$(lpad "hi" 5)
    if [ "$result" != "   hi" ]; then
        echo "FAIL: lpad('hi', 5) = '$result', expected '   hi'" >&2
        fail=1
    fi

    result=$(lpad "hi" 5 "0")
    if [ "$result" != "000hi" ]; then
        echo "FAIL: lpad('hi', 5, '0') = '$result', expected '000hi'" >&2
        fail=1
    fi

    if [ "$fail" -eq 0 ]; then
        echo "All pad self-tests passed."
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
