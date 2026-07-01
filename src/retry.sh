#!/bin/sh
# retry.sh — run a command up to N times with exponential backoff.
#
# Usage:
#   retry <max_attempts> <base_delay_seconds> -- <command> [args...]
#
# Returns the exit code of the command on success, or its last exit code
# after all attempts are exhausted.
set -u

retry() {
    max_attempts="$1"
    base_delay="$2"
    shift 2

    if [ "$1" = "--" ]; then
        shift
    fi

    attempt=1
    delay="$base_delay"

    while [ "$attempt" -le "$max_attempts" ]; do
        "$@"
        status=$?

        if [ "$status" -eq 0 ]; then
            return 0
        fi

        if [ "$attempt" -eq "$max_attempts" ]; then
            return "$status"
        fi

        sleep "$delay"
        delay=$((delay * 2))
        attempt=$((attempt + 1))
    done

    return "$status"
}

# ---------------------------------------------------------------------------
# Self-tests (run only when this script is executed directly, not sourced).
# ---------------------------------------------------------------------------
main() {
    fail_count=0

    # Test 1: command that always succeeds should return 0 on first try.
    retry 3 0 -- true
    if [ $? -ne 0 ]; then
        echo "FAIL: expected success for 'true'" >&2
        fail_count=$((fail_count + 1))
    fi

    # Test 2: command that always fails should return its exit code
    # after exhausting all attempts.
    retry 2 0 -- sh -c 'exit 7'
    if [ $? -ne 7 ]; then
        echo "FAIL: expected exit code 7 after exhausting attempts" >&2
        fail_count=$((fail_count + 1))
    fi

    # Test 3: command that fails once then succeeds should return 0.
    tmpfile=$(mktemp)
    printf '0' > "$tmpfile"
    retry 3 0 -- sh -c '
        count=$(cat "$1")
        if [ "$count" -lt 1 ]; then
            echo "$((count + 1))" > "$1"
            exit 1
        fi
        exit 0
    ' _ "$tmpfile"
    if [ $? -ne 0 ]; then
        echo "FAIL: expected eventual success after one failure" >&2
        fail_count=$((fail_count + 1))
    fi
    rm -f "$tmpfile"

    if [ "$fail_count" -eq 0 ]; then
        echo "All retry.sh self-tests passed."
        return 0
    else
        echo "$fail_count retry.sh self-test(s) failed."
        return 1
    fi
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
