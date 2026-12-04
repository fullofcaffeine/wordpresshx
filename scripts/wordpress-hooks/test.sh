#!/usr/bin/env bash
set -euo pipefail

# Check the generated contracts of WordPress 7.0 core hooks
# (packages/cli/project-api/wordpresshx/CoreHooks.hx):
#
#   bash scripts/wordpress-hooks/test.sh packages/cli/build/wphx.js
#
# 1. test-generator.py runs the generator's rules on a small hand-written
#    source tree with the host's PHP.
# 2. generate.sh --check regenerates CoreHooks.hx from the pinned WordPress
#    7.0 image and fails when the committed file differs.
# 3. test-wordpress.py runs the type recorder in a fresh WordPress 7.0 site
#    and fails when a contract receives an argument of another type, then
#    builds a plugin on generated contracts with the given wphx entry and runs
#    it there, with WP_DEBUG off and on.
#
# The compile-time checks of every contract run in
# packages/cli/scripts/test-project-api.py. scripts/examples/test-first-vertical.sh
# runs this script after the first-vertical check, which has already built
# wphx and pulled the WordPress image.

if [[ $# -ne 1 ]]; then
  echo "usage: test.sh <packages/cli/build/wphx.js>" >&2
  exit 2
fi
repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"

python3 "${repository_root}/scripts/wordpress-hooks/test-generator.py"
bash "${repository_root}/scripts/wordpress-hooks/generate.sh" --check
python3 "${repository_root}/scripts/wordpress-hooks/test-wordpress.py" "$1"
echo "core hook contract checks passed"
