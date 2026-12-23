#!/usr/bin/env bash
set -euo pipefail

# Build the hand-written twin of Recipe Cards (benchmarks/recipe-cards-php) in
# an empty directory: a copy of its files, `npm ci` from the committed lock,
# `wp-scripts build` and `wp-scripts plugin-zip`. The ZIP is
# DIRECTORY/recipe-cards.zip.
#
#   bash benchmarks/build-twin.sh DIRECTORY [--single]
#
# --single replaces the twin's recipe-cards.php and includes/ with
# benchmarks/recipe-cards-php-single/recipe-cards.php, the same PHP in one file.

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
twin="benchmarks/recipe-cards-php"
destination="${1:?usage: build-twin.sh DIRECTORY [--single]}"

mkdir -p "${destination}"
# The twin's own files, without node_modules, build output or the ZIP.
git -C "${repository_root}/${twin}" ls-files -z --cached --others --exclude-standard |
  (cd "${repository_root}/${twin}" && xargs -0 tar -cf -) |
  tar -xf - -C "${destination}"

if [[ "${2:-}" == "--single" ]]; then
  rm -rf "${destination:?}/includes"
  /bin/cp -f "${repository_root}/benchmarks/recipe-cards-php-single/recipe-cards.php" "${destination}/recipe-cards.php"
fi

cd "${destination}"
bash "${repository_root}/scripts/ci/fetch.sh" npm ci --ignore-scripts --no-audit --no-fund
npm run build
npm run plugin-zip
