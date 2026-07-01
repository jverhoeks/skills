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

case "${0##*/}" in
    upper.sh) main ;;
esac
