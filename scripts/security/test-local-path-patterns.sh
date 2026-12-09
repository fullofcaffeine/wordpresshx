#!/usr/bin/env bash
# Runs the three machine-local path checks on the same cases and requires each
# to give the expected verdict:
#   - scripts/lint/local-path-guard-staged.sh, with the case staged in a file;
#   - scripts/security/run-local-path-audit.sh, with the case committed;
#   - scripts/security/scan-beads-decoded-state.sh, with the case in a Beads
#     field, encoded as JSON the way bd writes it.
# Each case is the text as it appears in a committed file or a Beads note. The
# paths are assembled at run time, because the guards refuse literal ones.
# Accepting an elided path ("..." right after the prefix) is specific to the
# Beads scan and is tested in scripts/security/test-beads-decoded-state.sh.
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
for command_name in jq gitleaks; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "[local-path-test] ERROR: ${command_name} is required." >&2
    exit 1
  fi
done
without_git_env="${repository_root}/scripts/hooks/run-without-git-env.sh"
temporary_directory="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-local-path-test.XXXXXX")"
trap 'rm -rf "${temporary_directory}"' EXIT

case_number=0
failures=0
verdict() {
  if "$@" >/dev/null 2>&1; then
    echo accepted
  else
    echo rejected
  fi
}
check_case() {
  local expected="$1" text="$2" label="$3"
  case_number=$((case_number + 1))
  # A fresh repository for each case, because the audit reads all reachable history.
  local fixture="${temporary_directory}/case-${case_number}"
  bash "${without_git_env}" git init -q "${fixture}"
  printf 'working dir %s\n' "${text}" > "${fixture}/notes.txt"
  bash "${without_git_env}" git -C "${fixture}" add notes.txt
  local staged committed beads
  staged="$(cd "${fixture}" && verdict bash "${without_git_env}" \
    bash "${repository_root}/scripts/lint/local-path-guard-staged.sh")"
  bash "${without_git_env}" git -C "${fixture}" \
    -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "add notes"
  committed="$(cd "${fixture}" && verdict bash "${without_git_env}" \
    bash "${repository_root}/scripts/security/run-local-path-audit.sh")"
  # bd is written in Go, whose JSON encoder also writes <, > and & as \u003c,
  # \u003e and \u0026; jq does not, so its output is changed to match.
  jq -cn --arg description "working dir ${text}" \
    '{id: "example-case", description: $description}' \
    | sed -e 's/</\\u003c/g' -e 's/>/\\u003e/g' -e 's/&/\\u0026/g' > "${fixture}.jsonl"
  beads="$(cd "${repository_root}" && verdict \
    bash "${repository_root}/scripts/security/scan-beads-decoded-state.sh" "${fixture}.jsonl")"
  if [[ "${staged}" != "${expected}" || "${committed}" != "${expected}" || "${beads}" != "${expected}" ]]; then
    echo "[local-path-test] ERROR: ${label}: expected ${expected}; staged guard ${staged}, history audit ${committed}, Beads scan ${beads}" >&2
    failures=$((failures + 1))
  fi
}
expect_rejected() {
  check_case rejected "$1" "$2"
}
expect_accepted() {
  check_case accepted "$1" "$2"
}

b='\'
b2="${b}${b}"
users='Us''ers'
lowercase_users='us''ers'
home='ho''me'
folders='fol''ders'

expect_rejected "/${users}/example/project" "macOS user folder"
expect_rejected "/${home}/example/project" "Linux home"
expect_rejected "/var/${folders}/ab/xyz123/T/example-plugin" "macOS temporary folder"
expect_rejected "/private/var/${folders}/ab/xyz123/T/example-plugin" "private macOS temporary folder"
expect_rejected "C:${b}${users}${b}example${b}project" "Windows user folder"

# Windows writes either separator. A JSON file or a string literal doubles each
# backslash, and a path copied from a JSON log into one doubles it again.
expect_rejected "C:/${users}/example/project" "Windows user folder with forward slashes"
expect_rejected "C:${b}${users}/example/project" "Windows user folder, backslash then slash"
expect_rejected "C:/${users}${b}example${b}project" "Windows user folder, slash then backslash"
expect_rejected "C:${b2}${users}${b2}example${b2}project" "Windows user folder with doubled backslashes"
expect_rejected "C:${b2}${b2}${users}${b2}${b2}example" "Windows user folder with backslashes doubled twice"
expect_rejected "c:${b}${lowercase_users}${b}example${b}project" "Windows user folder in lowercase"
expect_rejected "C:${b2}${lowercase_users}${b2}example" "Windows user folder in lowercase with doubled backslashes"

# PHP's json_encode escapes each slash; the same text inside a JSON string has
# a doubled backslash before each slash.
expect_rejected "${b}/${users}${b}/example${b}/project" "macOS user folder with escaped slashes"
expect_rejected "${b2}/${users}${b2}/example${b2}/project" "macOS user folder with escaped slashes inside a JSON string"
expect_rejected "${b}/${home}${b}/example${b}/project" "Linux home with escaped slashes"
expect_rejected "${b}/var${b}/${folders}${b}/ab${b}/xyz123${b}/T${b}/example-plugin" "macOS temporary folder with escaped slashes"
expect_rejected "${b}/private${b}/var${b}/${folders}${b}/ab${b}/xyz123" "private macOS temporary folder with escaped slashes"

# Ordinary text with backslashes or a users segment is not a machine-local path.
expect_accepted "C:${b}Program Files${b}PHP${b}php.exe" "Windows path outside the user folders"
expect_accepted "C:${b2}Program Files${b2}PHP${b2}php.exe" "Windows path outside the user folders with doubled backslashes"
expect_accepted "the route regex /convert/(?P<grams>${b2}d+) matches digits" "regex with an escaped backslash"
expect_accepted "the pattern [A-Za-z]:${b2}${users}${b2}[^[:space:]]+" "text that quotes a Windows path pattern"
expect_accepted "GET /wp-json/wp/v2/${lowercase_users}/42" "REST route with a lowercase users segment"
expect_accepted "https://example.com/wp-json/wp/v2/${lowercase_users}/42" "URL with a lowercase users segment"
expect_accepted "https:${b}/${b}/example.com${b}/wp-json${b}/wp${b}/v2${b}/${lowercase_users}${b}/42" "URL with escaped slashes and a lowercase users segment"

# A path is still refused at the start of a line and after a space, a quote or
# a parenthesis. In a Beads note the line break before it is the JSON escape \n,
# whose n is a letter.
newline=$'\n'
expect_rejected "${newline}C:${b}${users}${b}example" "Windows user folder at the start of a line"
expect_rejected "${newline}c:${b}${lowercase_users}${b}example" "lowercase Windows user folder at the start of a line"
expect_rejected "${newline}/${users}/example/project" "macOS user folder at the start of a line"
expect_rejected "${newline}//${users}/example/project" "macOS user folder after a double slash at the start of a line"
expect_rejected "see C:${b}${users}${b}example" "Windows user folder after a space"
expect_rejected "see \"C:${b}${users}${b}example\"" "Windows user folder after a quote"
expect_rejected "see (C:${b}${users}${b}example)" "Windows user folder after a parenthesis"
expect_rejected "file:///${users}/example/project" "macOS user folder in a file URL"
expect_rejected "file:///C:/${users}/example/project" "Windows user folder in a file URL"

# A URL whose host is literally users (in either case) names no machine.
expect_accepted "http://${lowercase_users}/x" "URL whose host is users"
expect_accepted "see (https://${lowercase_users}/x)" "URL whose host is users, in parentheses"
expect_accepted "ftp://${users}/x" "URL whose host is Users"
expect_accepted "http://${home}/x" "URL whose host is home"

# A raw < ends a path in every check, so a placeholder segment right after a
# prefix is accepted in a committed file. The Beads scan sees bd's escaped form
# of the same text and accepts it through its elision rule.
expect_accepted "/${users}/<you>/project" "placeholder after the macOS user folder"
expect_accepted "C:${b}${users}${b}<you>${b}project" "placeholder after the Windows user folder"

if [[ "${failures}" != "0" ]]; then
  echo "[local-path-test] ERROR: ${failures} of ${case_number} cases failed." >&2
  exit 1
fi
echo "[local-path-test] All ${case_number} cases gave the expected verdict in the staged guard, the history audit, and the Beads scan."
