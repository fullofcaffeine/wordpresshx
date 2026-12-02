#!/usr/bin/env bash
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
mac_users="/Us""ers/"
linux_home="/ho""me/"
mac_temp="/var/fol""ders/"
mac_private_temp="/private/var/fol""ders/"
windows_users='[A-Za-z]:\\Us''ers\\'
absolute_local_pattern="(${mac_users}[^[:space:]\"'<>]+|${linux_home}[^[:space:]\"'<>]+|${mac_temp}[^[:space:]\"'<>]+|${mac_private_temp}[^[:space:]\"'<>]+|${windows_users}[^[:space:]\"'<>]+)"

# Every line that ever existed in reachable history was added by some commit,
# so reading each commit's diff once covers the same content as checking out
# every revision, without rescanning the whole tree for each commit. -m also
# diffs merge commits against each parent, so a line introduced while
# resolving a merge is not skipped. Binary files are ignored, as with git grep -I.
echo "[local-path-audit] Scanning every reachable Git revision"
findings="$(git -C "${repository_root}" log --all -m --extended-regexp \
  -G "${absolute_local_pattern}" --format='%h %s')"

if [[ -n "${findings}" ]]; then
  echo "[local-path-audit] ERROR: machine-local paths exist in reachable history." >&2
  echo "[local-path-audit] Commits whose changes add or remove such a path:" >&2
  printf '%s\n' "${findings}" | sed -n '1,40p' >&2
  echo "[local-path-audit] Added lines:" >&2
  git -C "${repository_root}" log --all -m --extended-regexp -G "${absolute_local_pattern}" \
    -p --format='commit %h' \
    | grep -E "^commit |^\+.*${absolute_local_pattern}" | sed -n '1,80p' >&2 || true
  exit 1
fi

echo "[local-path-audit] OK"
