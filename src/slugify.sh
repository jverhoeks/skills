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

case "${0##*/}" in
    slugify.sh) main ;;
esac
