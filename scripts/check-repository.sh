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

# Policy, contract, and lock tests.
python3 scripts/profiles/check-decision-lock.py
python3 scripts/profiles/check-classification-decision.py
python3 scripts/hook-contract/check-decision.py
python3 scripts/profiles/check-profile-isolation.py
python3 scripts/profiles/validate-profile-schema.py
python3 scripts/profiles/check-generated-catalogs.py
python3 scripts/profiles/test-profile-diff.py
python3 scripts/release/test-governance.py
python3 scripts/security/test-unsafe-boundary-policy.py
python3 scripts/licenses/test-license-policy.py
python3 scripts/php/test-emission-policy.py
python3 scripts/runtime-support/test-policy.py
python3 scripts/source-correlation/validate-contracts.py
python3 scripts/semantic-plan/test-contract.py
python3 scripts/contracts/validate-schema-authority.py
python3 scripts/output-context/validate-architecture.py
python3 scripts/ownership/test-contract.py
python3 scripts/generated-output-vcs/test-policy.py
python3 scripts/project-cli/test-contract.py
python3 -m py_compile scripts/determinism/compare-builds.py
python3 -m py_compile scripts/determinism/test-production.py
python3 -m py_compile scripts/project-cli/test-production.py
python3 -m py_compile scripts/scaffold/test-production.py
python3 scripts/docker/check-image-lock.py
python3 packages/cli/scripts/verify-dependency-lock.py
python3 packages/gutenberg/scripts/verify-dependency-lock.py --metadata-only

forbidden_dependency_pattern='\.\./wordpresshx-port|wordpresshx-port/(src|compiler|packages)|haxelib[[:space:]]+dev[^[:cntrl:]]*wordpresshx-port'
scan_output="$(mktemp)"
trap 'rm -f "${scan_output}"' EXIT
if git grep -nE "${forbidden_dependency_pattern}" -- \
  '*.hx' '*.hxml' '*.json' '*.yaml' '*.yml' '*.xml' \
  ':!.beads/**' ':!docs/**' ':!wordpress-hx-sdk-product-requirements.md' \
  > "${scan_output}" 2>/dev/null; then
  echo "direct dependency on wordpresshx-port internals detected:" >&2
  sed -n '1,80p' "${scan_output}" >&2
  exit 1
fi

floating_genes_dependency_pattern='(file:|link:)[^[:cntrl:]]*\.\./genes|haxelib[[:space:]]+dev[[:space:]]+genes([^[:alnum:]_.-]|$)|(^|[[:space:]])-cp[[:space:]]+\.\./genes([^[:alnum:]_.-]|$)'
if git grep -nE "${floating_genes_dependency_pattern}" -- \
  '*.hx' '*.hxml' '*.json' '*.yaml' '*.yml' '*.xml' \
  ':!.beads/**' ':!manifests/evidence/**' \
  > "${scan_output}" 2>/dev/null; then
  echo "floating dependency on the sibling genes checkout detected:" >&2
  sed -n '1,80p' "${scan_output}" >&2
  exit 1
fi

floating_reflaxe_dependency_pattern='haxelib[[:space:]]+dev[[:space:]]+reflaxe([^[:alnum:]_.-]|$)|(^|[[:space:]])-cp[[:space:]]+\.\./haxe\.compilerdev\.reference/reflaxe([^[:alnum:]_.-]|$)'
if git grep -nE "${floating_reflaxe_dependency_pattern}" -- \
  '*.hx' '*.hxml' '*.json' '*.yaml' '*.yml' '*.xml' \
  ':!.beads/**' ':!manifests/evidence/**' ':!compiler/reflaxe.php/provenance.json' \
  > "${scan_output}" 2>/dev/null; then
  echo "floating dependency on a sibling Reflaxe checkout detected:" >&2
  sed -n '1,80p' "${scan_output}" >&2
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
