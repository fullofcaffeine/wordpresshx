#!/usr/bin/env bash
set -euo pipefail

# Build Recipe Cards with wphx and its hand-written twin with wp-scripts, and
# measure what each costs: sizes, the work of a WordPress 7.0 request, and
# request times (benchmarks/measure-costs.py), then with --builds the build
# times (benchmarks/measure-build-times.py). It fails when the two plugins do
# not answer alike, when the Haxe build makes more database
# queries than the twin, or when it passes another limit.
#
#   bash benchmarks/measure-costs.sh [--builds]
#
# It needs what scripts/examples/test-first-vertical.sh needs. The results go
# to standard output as Markdown. CI runs it in the plugin-costs job.
# benchmarks/costs.md explains the results.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
if [[ $# -gt 1 || ( $# -eq 1 && "$1" != "--builds" ) ]]; then
  echo "usage: measure-costs.sh [--builds]" >&2
  exit 2
fi

scratch="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-measure-costs-XXXXXX")"
trap 'rm -rf "${scratch}"' EXIT
haxe="${scratch}/first-vertical"
twin="${scratch}/recipe-cards-php"

{
  npm --prefix "${repository_root}/packages/cli" run build
  mkdir "${haxe}"
  git -C "${repository_root}/examples/first-vertical" ls-files -z --cached --others --exclude-standard |
    (cd "${repository_root}/examples/first-vertical" && xargs -0 tar -cf -) |
    tar -xf - -C "${haxe}"
  (cd "${haxe}" && node "${repository_root}/packages/cli/build/wphx.js" build)
  bash "${repository_root}/benchmarks/build-twin.sh" "${twin}"
} >&2

python3 "${repository_root}/benchmarks/measure-costs.py" \
  "${haxe}/dist/recipe-cards.zip" "${twin}/recipe-cards.zip" --times "${WPHX_COSTS_ROUNDS:-200}"
if [[ "${1:-}" == "--builds" ]]; then
  echo
  python3 "${repository_root}/benchmarks/measure-build-times.py" "${repository_root}/packages/cli/build/wphx.js" "${twin}"
fi
