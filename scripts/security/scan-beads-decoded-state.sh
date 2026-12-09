#!/usr/bin/env bash
set -euo pipefail

if [[ "$#" != "1" ]]; then
  echo "usage: scan-beads-decoded-state.sh <decoded-state-file>" >&2
  exit 2
fi

repository_root="$(git rev-parse --show-toplevel)"
decoded_state="$1"
if [[ ! -s "${decoded_state}" ]]; then
  echo "[beads-decoded-scan] ERROR: decoded Beads state is missing or empty." >&2
  exit 1
fi
if ! command -v gitleaks >/dev/null 2>&1; then
  echo "[beads-decoded-scan] ERROR: gitleaks is required." >&2
  exit 1
fi

# The decoded state is JSON, which writes each backslash in a value as two, and
# a value copied from other JSON may already hold escaped separators: "\/" from
# encoders that escape slashes, or doubled backslashes from a Windows log. So a
# Windows separator is any run of backslashes or slashes, and a slash may follow
# any number of backslashes.
mac_users='/Us''ers\\*/'
linux_home='/ho''me\\*/'
mac_temp='/var\\*/fol''ders\\*/'
mac_private_temp='/private\\*/var\\*/fol''ders\\*/'
windows_users='[A-Za-z]:[\\/]+Us''ers[\\/]+'
absolute_local_pattern="(${mac_users}[^[:space:]\"'<>]+|${linux_home}[^[:space:]\"'<>]+|${mac_temp}[^[:space:]\"'<>]+|${mac_private_temp}[^[:space:]\"'<>]+|${windows_users}[^[:space:]\"'<>]+)"

# An explicitly elided path is allowed: a machine-local prefix whose next path
# segment is exactly "...", for example the macOS temporary prefix followed by
# ".../project/runtime". Such text names no user and no machine, because the
# identifying segment is the one that was replaced. Notes use this form to say
# where something ran, and old states of a note stay in Beads history forever.
#
# The rule is applied by masking only the prefix and its "..." segment, then
# running the unchanged pattern on the result. So everything else still fails:
# a real name after the prefix, "..." in a later segment, a segment that only
# starts with dots, and a second machine-local path later in the same text.
local_prefix_pattern="(${mac_private_temp}|${mac_temp}|${mac_users}|${linux_home}|${windows_users})"
segment_end_pattern='($|[/\\[:space:]"'"'"'<>])'
checked_state="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-beads-checked.XXXXXX")"
trap 'rm -f "${checked_state}"' EXIT
sed -E "s#${local_prefix_pattern}\\.\\.\\.${segment_end_pattern}#[elided-local-path]\\2#g" "${decoded_state}" > "${checked_state}"

if grep -En "${absolute_local_pattern}" "${checked_state}" >/dev/null; then
  echo "[beads-decoded-scan] ERROR: machine-local paths exist in decoded Beads state or history." >&2
  grep -En "${absolute_local_pattern}" "${checked_state}" | sed -n '1,40p' >&2
  exit 1
fi

gitleaks stdin \
  --redact \
  --config "${repository_root}/.gitleaks.toml" \
  --no-banner < "${decoded_state}"
