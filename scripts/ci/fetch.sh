#!/usr/bin/env bash
# Run one network fetch with a time limit per attempt and at most two more
# attempts. A fetch is a download or install that is safe to run again:
# haxelib install, lix download, npm ci, docker pull and the like.
#
#   bash scripts/ci/fetch.sh COMMAND [ARGUMENT...]
#
# An attempt that fails or passes its time limit is tried again after a short
# fixed wait, three attempts in all. Each failed attempt prints why; after the
# third, the last line is "network fetch failed after 3 attempts: COMMAND" and
# the exit status is that of the last attempt.
#
# WPHX_FETCH_ATTEMPT_SECONDS sets the time limit of one attempt (default 120;
# no fetch step measured in CI took 40 s), and WPHX_FETCH_BACKOFF_SECONDS the
# wait between attempts (default 10).
#
# Never run a test through this: a test that passes only on a second try is a
# flaky test, and AGENTS.md forbids retries that hide flakiness.
set -euo pipefail

if (($# == 0)); then
  echo "usage: fetch.sh COMMAND [ARGUMENT...]" >&2
  exit 2
fi

attempts=3
attempt_seconds="${WPHX_FETCH_ATTEMPT_SECONDS:-120}"
backoff_seconds="${WPHX_FETCH_BACKOFF_SECONDS:-10}"

# GNU timeout (gtimeout from Homebrew coreutils on macOS). --foreground keeps
# the command in the caller's process group, so Ctrl-C still reaches it. At
# the limit the command gets SIGTERM, and SIGKILL 10 s later.
if command -v timeout >/dev/null 2>&1; then
  limit=(timeout --foreground --kill-after=10 "${attempt_seconds}")
elif command -v gtimeout >/dev/null 2>&1; then
  limit=(gtimeout --foreground --kill-after=10 "${attempt_seconds}")
else
  # macOS without coreutils: the alarm survives exec and ends the command
  # with SIGALRM (status 142).
  limit=(perl -e 'alarm shift; exec { $ARGV[0] } @ARGV; print STDERR "fetch.sh: cannot run $ARGV[0]: $!\n"; exit 127' "${attempt_seconds}")
fi

# Ctrl-C ends the fetch; it does not start another attempt.
trap 'trap - INT; kill -INT "$$"' INT

for ((attempt = 1; ; attempt++)); do
  status=0
  "${limit[@]}" "$@" || status=$?
  case "${status}" in
    0) exit 0 ;;
    # A missing or non-executable command is not a network failure.
    126 | 127) exit "${status}" ;;
    124 | 142) outcome="stalled and was stopped after ${attempt_seconds} s" ;;
    *) outcome="failed with exit status ${status}" ;;
  esac
  echo "network fetch attempt ${attempt} of ${attempts} ${outcome}: $*" >&2
  if ((attempt == attempts)); then
    echo "network fetch failed after ${attempts} attempts: $*" >&2
    exit "${status}"
  fi
  sleep "${backoff_seconds}"
done
