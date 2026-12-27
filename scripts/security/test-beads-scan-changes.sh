#!/usr/bin/env bash
# Test which histories run-beads-gitleaks.sh reads, with a fake bd that keeps each record and its history in a file.
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-beads-scan-changes.XXXXXX")"
trap 'rm -rf "${temporary_directory}"' EXIT
mkdir "${temporary_directory}/bin" "${temporary_directory}/records" "${temporary_directory}/history"
reads="${temporary_directory}/reads"

cat > "${temporary_directory}/bin/bd" <<'SH'
#!/usr/bin/env bash
set -euo pipefail
shift 2 # -C <repository>
case "$1" in
  context) ;;
  version) echo "bd of the test ${FAKE_BD_VERSION:-1}" ;;
  export) cat "${FAKE_BEADS}"/records/* ;;
  history)
    echo "$2" >> "${FAKE_BEADS}/reads"
    cat "${FAKE_BEADS}/history/$2"
    if [[ "${FAKE_CHANGE:-}" == "$2" ]]; then
      echo '{"_type":"issue","id":"wx-3","updated_at":"during the scan"}' > "${FAKE_BEADS}/records/wx-3"
    fi
    ;;
  *) exit 2 ;;
esac
SH
chmod 700 "${temporary_directory}/bin/bd"

# record <id> <updated_at> [history text]
record() {
  printf '{"_type":"issue","id":"%s","updated_at":"%s"}\n' "$1" "$2" > "${temporary_directory}/records/$1"
  # As bd writes it: each revision has the whole issue, with a field in each line.
  printf '[\n  {\n    "id": "%s",\n    "notes": "nothing"\n  },\n  {\n    "id": "%s",\n    "notes": "%s"\n  }\n]\n' "$1" "$1" "${3:-nothing}" > "${temporary_directory}/history/$1"
}

# expect <passes|fails> <issues whose history the scan reads> <what is tested> [option]
expect() {
  : > "${reads}"
  local result=passes
  PATH="${temporary_directory}/bin:${PATH}" FAKE_BEADS="${temporary_directory}" WORDPRESSHX_BEADS_SCAN_STATE="${temporary_directory}/state" \
    bash "${repository_root}/scripts/security/run-beads-gitleaks.sh" "${@:4}" > "${temporary_directory}/output" 2>&1 || result=fails
  # The first read is the probe of the history reader.
  local read_ids
  read_ids="$(sed 1d "${reads}" | tr '\n' ' ')"
  if [[ "${result}" != "$1" || "${read_ids% }" != "$2" ]]; then
    echo "[beads-scan-changes-test] ERROR: $3: ${result} after reading the history of '${read_ids% }', expected: $1, '$2'" >&2
    sed -n '1,20p' "${temporary_directory}/output" >&2
    exit 1
  fi
}

record wx-1 "first"
record wx-2 "first"
expect passes "wx-1 wx-2" "the first scan reads every history"
expect passes "" "a second scan without a change reads none"
record wx-2 "second"
expect passes "wx-2" "a changed issue is read again"
record wx-3 "first"
expect passes "wx-3" "a new issue is read"
expect passes "wx-1 wx-2 wx-3" "--full reads every history" --full
FAKE_BD_VERSION=2 expect passes "wx-1 wx-2 wx-3" "another bd reads every history"
expect passes "wx-1 wx-2 wx-3" "the state of other rules is not kept"

# A machine-local path in the history of a changed issue stops the scan, also when it runs again.
leaked="/Us""ers/someone/project"
record wx-1 "second" "${leaked}"
expect fails "wx-1" "a finding in a changed history"
expect fails "wx-1" "the same finding again"
record wx-1 "third"
expect passes "wx-1" "the finding is gone"

# Every current record is scanned, also those of issues that did not change.
printf '{"_type":"memory","key":"note","value":"%s"}\n' "${leaked}" > "${temporary_directory}/records/memory"
expect fails "" "a finding in a record without a history"
grep -Fq "the finding is in a current record" "${temporary_directory}/output"
record wx-1 "changed too"
expect fails "" "a finding in a record shows up before a history is read"
rm "${temporary_directory}/records/memory"
expect passes "wx-1" "the finding in the record is gone"

record wx-2 "third"
FAKE_CHANGE=wx-2 expect fails "wx-2" "a record changes while the scan runs"
grep -Fq "Beads changed while the scan ran" "${temporary_directory}/output"
expect passes "wx-3" "the next scan reads what changed meanwhile"

echo "[beads-scan-changes-test] A scan reads the history of the issues that changed, and of all when a rule changed."
