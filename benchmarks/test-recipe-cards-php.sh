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
# --single replaces the twin's recipe-cards.php and includes/ with
# benchmarks/recipe-cards-php-single/recipe-cards.php, the same PHP in one
# file. The block files, package.json and the lock stay the same.
#
# The build runs in a temporary copy of the twin's files: `npm ci` from the
# committed lock, `wp-scripts build`, then `wp-scripts plugin-zip`. The
# temporary copy and the WordPress containers are removed when it ends.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
twin="benchmarks/recipe-cards-php"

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

# The twin's own files, without node_modules, build output or the ZIP.
git -C "${repository_root}" ls-files -z --cached --others --exclude-standard -- "${twin}" |
  (cd "${repository_root}" && xargs -0 tar -cf -) |
  tar -xf - -C "${scratch}"

if [[ "${layout}" == "single" ]]; then
  rm -rf "${scratch:?}/${twin}/includes"
  /bin/cp -f "${repository_root}/benchmarks/recipe-cards-php-single/recipe-cards.php" "${scratch}/${twin}/recipe-cards.php"
fi

(
  cd "${scratch}/${twin}"
  npm ci --ignore-scripts --no-audit --no-fund
  npm run build
  npm run plugin-zip
)

# The editor check uses the Gutenberg build tooling's playwright package.
if [[ ! -f "${repository_root}/packages/gutenberg/build-tooling/node_modules/playwright/package.json" ]]; then
  npm --prefix "${repository_root}/packages/gutenberg/build-tooling" ci --ignore-scripts --no-audit --no-fund
fi

python3 "${repository_root}/scripts/examples/test-first-vertical.py" --twin "${scratch}/${twin}/recipe-cards.zip"
echo "Recipe Cards twin WordPress check passed (${layout} layout)"
