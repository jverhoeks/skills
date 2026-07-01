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

case "${0##*/}" in
    trim.sh) main ;;
esac
