#!/usr/bin/env bash
# Run a command without the repository-local variables Git exports to hooks.
#
# From a linked worktree, Git gives hooks an absolute GIT_DIR and GIT_INDEX_FILE.
# A check that runs `git init` in a temporary directory would then re-initialise
# this repository, and `git config` would write to its .git/config. That is how a
# fixture identity authored 91 commits in August 2026. Hooks run every check that
# may create its own repositories through this wrapper. Staged-content checks
# must not use it, because they need the index Git chose for this commit.
set -euo pipefail

unset_arguments=()
while IFS= read -r variable; do
  if [[ -n "${variable}" ]]; then
    unset_arguments+=("-u" "${variable}")
  fi
done < <(git rev-parse --local-env-vars)

exec env "${unset_arguments[@]}" "$@"
