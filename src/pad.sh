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

case "${0##*/}" in
    pad.sh) main ;;
esac
