#!/usr/bin/env bash
set -euo pipefail

# Build the hand-written PHP and JavaScript twin of Recipe Cards
# (benchmarks/recipe-cards-php) and run the first-vertical WordPress 7.0 check
# on its ZIP: the same install, HTTP, settings, block editor and removal
# assertions that scripts/examples/test-first-vertical.sh runs on the wphx
# build (scripts/examples/test-first-vertical.py --twin).
#
#   bash benchmarks/test-recipe-cards-php.sh            # the twin as written
#   bash benchmarks/test-recipe-cards-php.sh --single   # the one-file layout
#
# benchmarks/build-twin.sh builds the ZIP in a temporary directory, which is
# removed with the WordPress containers when this ends.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"

layout="files"
case "${1:-}" in
  "") ;;
  --single) layout="single" ;;
  *)
    echo "usage: test-recipe-cards-php.sh [--single]" >&2
    exit 2
    ;;
esac

for command_name in docker git npm python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "the Recipe Cards twin check requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null
docker compose version >/dev/null

scratch="$(mktemp -d "${TMPDIR:-/tmp}/wordpresshx-recipe-cards-php-XXXXXX")"
trap 'rm -rf "${scratch}"' EXIT

if [[ "${layout}" == "single" ]]; then
  bash "${repository_root}/benchmarks/build-twin.sh" "${scratch}/recipe-cards-php" --single
else
  bash "${repository_root}/benchmarks/build-twin.sh" "${scratch}/recipe-cards-php"
fi

# The editor check uses the Gutenberg build tooling's playwright package.
bash "${repository_root}/packages/gutenberg/scripts/install-build-tooling.sh"

python3 "${repository_root}/scripts/examples/test-first-vertical.py" --twin "${scratch}/recipe-cards-php/recipe-cards.zip"
echo "Recipe Cards twin WordPress check passed (${layout} layout)"
