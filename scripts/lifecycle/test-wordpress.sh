#!/usr/bin/env bash
set -euo pipefail

# Check plugin activation, deactivation and uninstall in WordPress 7.0, on a
# single site and on a multisite network:
#
#   bash scripts/lifecycle/test-wordpress.sh packages/cli/build/wphx.js
#
# scripts/wordpress-options/generate.sh --check first proves that
# packages/cli/project-api/wordpresshx/plan/CoreOptions.hx, the WordPress 7.0
# option names a plugin's settings may not use (so uninstall.php never
# deletes one), is the generator's output for the pinned image.
# test-wordpress.py then builds the probe plugin in scripts/lifecycle/probe/
# with the given wphx entry and lists every check. The generated uninstall.php is
# also checked against recording stand-ins in
# packages/cli/scripts/test-project-api.py. CI runs this script as its own
# compiler-lane step, after scripts/examples/test-first-vertical.sh has built
# wphx and pulled the WordPress image.

if [[ $# -ne 1 ]]; then
  echo "usage: test-wordpress.sh <packages/cli/build/wphx.js>" >&2
  exit 2
fi
repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"

for command_name in docker haxelib node python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "the lifecycle WordPress check requires ${command_name}" >&2
    exit 1
  fi
done
docker info >/dev/null
docker compose version >/dev/null

# The option names that uninstall.php may never delete, regenerated from the
# pinned WordPress 7.0 image and compared with the committed file.
bash "${repository_root}/scripts/wordpress-options/generate.sh" --check
python3 "${repository_root}/scripts/lifecycle/test-wordpress.py" "$1"
echo "plugin lifecycle WordPress check passed"
