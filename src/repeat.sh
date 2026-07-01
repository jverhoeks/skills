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

case "${0##*/}" in
    repeat.sh) main ;;
esac
