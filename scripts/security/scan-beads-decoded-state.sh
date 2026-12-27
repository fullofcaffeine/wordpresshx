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

# The decoded state is JSON, which writes each backslash in a value as two. The
# shared patterns accept that form and the other escaped forms of each prefix.
source "$(dirname "${BASH_SOURCE[0]}")/local-path-patterns.sh"

# An explicitly elided path is allowed: a machine-local prefix whose next path
# segment is exactly "...", for example the macOS temporary prefix followed by
# ".../project/runtime". Such text names no user and no machine, because the
# identifying segment is the one that was replaced. Notes use this form to say
# where something ran, and old states of a note stay in Beads history forever.
# A placeholder segment such as "<you>" (lowercase letters, digits or hyphens in
# angle brackets) is elided in the same way. bd writes < and > as \u003c and
# \u003e, which is the form matched here; a raw < already ends a path.
#
# The rule is applied by masking only the prefix and its elided segment, then
# running the unchanged pattern on the result. So everything else still fails:
# a real name after the prefix, an elided segment later in the path, a segment
# that only starts with the elision, and a second machine-local path later in
# the same text. The shared prefix pattern has three groups and the elided
# segment one more, so the segment end is group 5.
elided_segment_pattern='(\.\.\.|\\+u003c[a-z0-9-]+\\+u003e)'
segment_end_pattern='($|[/\\[:space:]"'"'"'<>])'
checked_state="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-beads-checked.XXXXXX")"
trap 'rm -f "${checked_state}"' EXIT
sed -E "s#${local_prefix_pattern}${elided_segment_pattern}${segment_end_pattern}#[elided-local-path]\\5#g" "${decoded_state}" > "${checked_state}"

if grep -En "${absolute_local_pattern}" "${checked_state}" >/dev/null; then
  echo "[beads-decoded-scan] ERROR: machine-local paths exist in decoded Beads state or history." >&2
  grep -En "${absolute_local_pattern}" "${checked_state}" | sed -n '1,40p' >&2
  exit 1
fi

gitleaks stdin \
  --redact \
  --verbose \
  --config "${repository_root}/.gitleaks.toml" \
  --no-banner < "${decoded_state}"
