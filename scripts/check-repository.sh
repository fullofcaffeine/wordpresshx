#!/usr/bin/env bash
# Repository checks run by the pre-commit and pre-push hooks and by CI.
#
# Every check here runs code or scans tracked source. This script used to be
# 13,671 lines, most of them assertions that compared committed receipts with
# hand-typed copies of themselves and a list of 1,035 required paths. Those
# were removed on 2026-12-01 (wordpresshx-4uh.3): the PR's CI run is the
# evidence, and a missing file fails the build or test that uses it. See
# AGENTS.md, "Prefer Executable Contracts Over Architecture Ceremony".
set -euo pipefail

repository_root="$(git rev-parse --show-toplevel)"
cd "${repository_root}"

# Strictly typed Haxe: no Dynamic, Any, cast, Reflect or untyped in any tracked
# Haxe file (the 583 findings of the July 2026 baseline are all removed).
python3 scripts/lint/haxe-weak-type-guard.py --self-test
git ls-files -z -- '*.hx' | xargs -0 python3 scripts/lint/haxe-weak-type-guard.py

# The Haxe format guard gives the formatter files, never a folder: after a
# local CLI build, packages/cli/build/browser-sdk links back to the checkout
# and the formatter follows links. A stub formatter records the files, so this
# needs no Haxe.
bash scripts/lint/test-hx-format-guard.sh

# Self-tests of schema validators that other tests import, and the project-CLI
# contract fixtures. No CI job runs these elsewhere. Checks that a CI job or a
# package test already runs (profile diff and catalogs, licenses, semantic plan,
# schema authority, ownership, image and dependency locks) are not repeated here.
python3 scripts/profiles/validate-profile-schema.py
python3 scripts/source-correlation/validate-contracts.py
python3 scripts/project-cli/test-contract.py

# How the dev shutdown test writes a stale compile-server lease, against
# leases written by hand (whatever digits the process IDs share with the rest).
python3 packages/cli/scripts/test-dev-shutdown.py --self-test

# The Gutenberg build tooling installer runs npm ci only when no completed
# install of the current lock is there (a stub npm records the calls, so
# nothing is downloaded).
bash packages/gutenberg/scripts/test-install-build-tooling.sh

# Genes is pinned once, in packages/gutenberg/dependency-lock.json. The Lix
# library files of packages/cli and packages/gutenberg are generated from that
# entry; this fails when one of them was not regenerated.
python3 scripts/lib/genes_pin.py self-test
python3 scripts/lib/parallel_checks.py --self-test
python3 scripts/lib/genes_pin.py check

# The density benchmark (benchmarks/README.md): the tokenizer rules, and a
# count that fails when a file of either side has no place in its file table.
python3 benchmarks/count-density.py --self-test
python3 benchmarks/count-density.py >/dev/null
# The limits of the cost benchmark can fail; the plugin-costs job applies them.
python3 benchmarks/measure-costs.py --self-test

forbidden_dependency_pattern='\.\./wordpresshx-port|wordpresshx-port/(src|compiler|packages)|haxelib[[:space:]]+dev[^[:cntrl:]]*wordpresshx-port'
scan_output="$(mktemp)"
trap 'rm -f "${scan_output}"' EXIT
if git grep -nE "${forbidden_dependency_pattern}" -- \
  '*.hx' '*.hxml' '*.json' '*.yaml' '*.yml' '*.xml' \
  ':!.beads/**' ':!docs/**' \
  > "${scan_output}" 2>/dev/null; then
  echo "direct dependency on wordpresshx-port internals detected:" >&2
  sed -n '1,80p' "${scan_output}" >&2
  exit 1
fi

floating_genes_dependency_pattern='(file:|link:)[^[:cntrl:]]*\.\./genes|haxelib[[:space:]]+dev[[:space:]]+genes([^[:alnum:]_.-]|$)|(^|[[:space:]])-cp[[:space:]]+\.\./genes([^[:alnum:]_.-]|$)'
if git grep -nE "${floating_genes_dependency_pattern}" -- \
  '*.hx' '*.hxml' '*.json' '*.yaml' '*.yml' '*.xml' \
  ':!.beads/**' \
  > "${scan_output}" 2>/dev/null; then
  echo "floating dependency on the sibling genes checkout detected:" >&2
  sed -n '1,80p' "${scan_output}" >&2
  exit 1
fi

floating_reflaxe_dependency_pattern='haxelib[[:space:]]+dev[[:space:]]+reflaxe([^[:alnum:]_.-]|$)|(^|[[:space:]])-cp[[:space:]]+\.\./haxe\.compilerdev\.reference/reflaxe([^[:alnum:]_.-]|$)'
if git grep -nE "${floating_reflaxe_dependency_pattern}" -- \
  '*.hx' '*.hxml' '*.json' '*.yaml' '*.yml' '*.xml' \
  ':!.beads/**' ':!compiler/reflaxe.php/provenance.json' \
  > "${scan_output}" 2>/dev/null; then
  echo "floating dependency on a sibling Reflaxe checkout detected:" >&2
  sed -n '1,80p' "${scan_output}" >&2
  exit 1
fi

# A committed Beads export makes every open pull request conflict after each
# merge. A branch that resolves its one-time conflict by keeping the file
# would bring that back.
if git ls-files --error-unmatch .beads/issues.jsonl >/dev/null 2>&1; then
  echo ".beads/issues.jsonl must not be tracked; run: git rm --cached .beads/issues.jsonl" >&2
  exit 1
fi

# These Oracle reports keep reviewer-authored Markdown hard-break spaces.
git diff --check HEAD -- \
  . \
  ':!review/oracle/results/adr019-review-9b855b9/ORACLE-ADR019-REVIEW.md' \
  ':!review/oracle/results/adr019-rereview-0542155/ORACLE-ADR019-REREVIEW.md' \
  ':!review/oracle/results/adr019-rereview-2-2ca5fca/ORACLE-ADR019-REREVIEW-2.md'

bash scripts/ci/check-security-tooling.sh

echo "repository bootstrap checks passed"
