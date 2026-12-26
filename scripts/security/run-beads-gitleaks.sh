#!/usr/bin/env bash
# Scan the decoded Beads records and their history for secrets and machine-local
# paths, before scripts/beads/push-safe.sh publishes them.
#
#     run-beads-gitleaks.sh [--full]
#
# Reading the history takes one bd process for each issue, seconds each. So the
# script keeps the records that its last passing scan read, and then reads the
# history of an issue only when its record differs from the one of that scan. An
# update of an issue changes its record, updated_at at least, so an equal record
# has no new history. Every current record is scanned each time. The history of
# every issue is read when there is no earlier scan in this clone, when a rule,
# this script, gitleaks or bd changed, and with --full.
set -euo pipefail

full=false
if [[ "${1:-}" == "--full" ]]; then
  full=true
  shift
fi
if [[ "$#" -ne 0 ]]; then
  echo "usage: run-beads-gitleaks.sh [--full]" >&2
  exit 2
fi

repository_root="$(git rev-parse --show-toplevel)"

for command_name in bd jq gitleaks; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "[beads-gitleaks] ERROR: ${command_name} is required." >&2
    exit 1
  fi
done

stock_bd="$(command -v bd)"
if ! "${stock_bd}" -C "${repository_root}" context >/dev/null 2>&1; then
  echo "[beads-gitleaks] ERROR: the repository Beads database is unavailable." >&2
  exit 1
fi

umask 077
decoded_state="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-beads-decoded.XXXXXX")"
history_probe="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-beads-history-probe.XXXXXX")"
history_error="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-beads-history-error.XXXXXX")"
live_records="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-beads-live-records.XXXXXX")"
records="$(mktemp "${TMPDIR:-/tmp}/wordpresshx-beads-records.XXXXXX")"
audit_root=""
cleanup() {
  rm -f "${decoded_state}" "${history_probe}" "${history_error}" "${live_records}" "${records}"
  if [[ -n "${audit_root}" ]]; then
    rm -rf "${audit_root}"
  fi
}
trap cleanup EXIT

"${stock_bd}" -C "${repository_root}" export --all | LC_ALL=C sort > "${live_records}"
live_issue_ids="$(jq -r 'select(type == "object" and (.id | type == "string")) | .id' "${live_records}" | sort -u)"
probe_issue="$(printf '%s\n' "${live_issue_ids}" | awk 'NF { print; exit }')"
if [[ -z "${probe_issue}" ]]; then
  echo "[beads-gitleaks] ERROR: no issue IDs were exported from the Beads database." >&2
  exit 1
fi

history_bd="${stock_bd}"
history_root="${repository_root}"
if ! "${stock_bd}" -C "${repository_root}" history "${probe_issue}" --json > "${history_probe}" 2> "${history_error}"; then
  if ! grep -Fq 'converting NULL to string is unsupported' "${history_error}" &&
    ! grep -Fq 'converting NULL to string is unsupported' "${history_probe}"; then
    echo "[beads-gitleaks] ERROR: bd history failed for an unknown reason; publication remains blocked." >&2
    sed -n '1,20p' "${history_error}" >&2
    jq -r '.error // empty' "${history_probe}" 2>/dev/null | sed -n '1,5p' >&2 || true
    exit 1
  fi

  if [[ ! -d "${repository_root}/.beads/embeddeddolt" ]]; then
    echo "[beads-gitleaks] ERROR: the known NULL-history fallback only supports a copied embedded-Dolt database." >&2
    exit 1
  fi

  echo "[beads-gitleaks] Released bd cannot decode migrated NULL history fields; using the pinned read-only compatibility reader." >&2
  history_bd="$(bash "${repository_root}/scripts/beads/build-history-reader.sh")"
  audit_root="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-beads-history-audit.XXXXXX")"
  mkdir -p "${audit_root}/.beads"
  chmod 700 "${audit_root}" "${audit_root}/.beads"
  cp -rf "${repository_root}/.beads/embeddeddolt" "${audit_root}/.beads/embeddeddolt"
  for metadata_file in config.yaml metadata.json .local_version; do
    if [[ -f "${repository_root}/.beads/${metadata_file}" ]]; then
      cp -f "${repository_root}/.beads/${metadata_file}" "${audit_root}/.beads/${metadata_file}"
    fi
  done
  git -C "${audit_root}" init -q
  history_root="${audit_root}"
fi

"${history_bd}" -C "${history_root}" export --all | LC_ALL=C sort > "${records}"
issue_ids="$(jq -r 'select(type == "object" and (.id | type == "string")) | .id' "${records}" | sort -u)"
if [[ "${issue_ids}" != "${live_issue_ids}" ]]; then
  echo "[beads-gitleaks] ERROR: the audit reader did not expose the same complete issue ID set as released bd." >&2
  exit 1
fi
issue_count="$(printf '%s\n' "${issue_ids}" | awk 'NF { count++ } END { print count + 0 }')"


# What the last passing scan of this clone read, in a file that is named after the rules it used.
state_directory="${WORDPRESSHX_BEADS_SCAN_STATE:-$(git rev-parse --path-format=absolute --git-common-dir)/wordpresshx-tools/beads-scan}"
rules="$({
  cat "${repository_root}/scripts/security/run-beads-gitleaks.sh" "${repository_root}/scripts/security/scan-beads-decoded-state.sh" \
    "${repository_root}/scripts/security/local-path-patterns.sh" "${repository_root}/.gitleaks.toml"
  gitleaks version
  "${history_bd}" -C "${history_root}" version
} | git hash-object --stdin)"
scanned="${state_directory}/${rules}.jsonl"
changed_ids="${issue_ids}"
if [[ "${full}" == false && -f "${scanned}" ]]; then
  changed_ids="$(LC_ALL=C comm -13 "${scanned}" "${records}" |
    jq -r 'select(type == "object" and (.id | type == "string")) | .id' | sort -u)"
fi
changed_count="$(printf '%s\n' "${changed_ids}" | awk 'NF { count++ } END { print count + 0 }')"

# The records first: a finding in them shows up in seconds, before any history is read.
echo "[beads-gitleaks] Scanning all current Beads records"
if ! bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${records}"; then
  echo "[beads-gitleaks] ERROR: the finding is in a current record: 'Line' counts the lines of \`bd export --all | LC_ALL=C sort\`." >&2
  exit 1
fi

# A history repeats the whole issue for each of its revisions, one JSON field in a line. A line that was there before
# holds nothing new, so each line is scanned once for an issue. That is a small part of the text, 2 to 5 percent.
echo "[beads-gitleaks] Scanning the history of ${changed_count} of ${issue_count} issues"
while IFS= read -r issue_id; do
  if [[ -n "${issue_id}" ]]; then
    "${history_bd}" -C "${history_root}" history "${issue_id}" --json | awk '!seen[$0]++'
  fi
done <<< "${changed_ids}" > "${decoded_state}"
if [[ -s "${decoded_state}" ]]; then
  bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${decoded_state}"
fi

mkdir -p "${state_directory}"
chmod 700 "${state_directory}"
find "${state_directory}" -name '*.jsonl' ! -name "${rules}.jsonl" -delete
cp -f "${records}" "${scanned}.new"
mv -f "${scanned}.new" "${scanned}"

# A record that changed while the scan ran would be published without a scan of its new state.
if ! "${stock_bd}" -C "${repository_root}" export --all | LC_ALL=C sort | cmp -s - "${live_records}"; then
  echo "[beads-gitleaks] ERROR: Beads changed while the scan ran, so its newest state was not scanned. Run the command again: it scans only what changed." >&2
  exit 1
fi

echo "[beads-gitleaks] OK"
