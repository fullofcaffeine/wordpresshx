#!/usr/bin/env bash
set -euo pipefail

# Copy the Haxe side of the benchmark to a new directory, ready for `wphx
# build`: the plugin source of benchmarks/recipe-cards-haxe, which stays as it
# is, with the project files of examples/first-vertical, which `wphx new plugin`
# writes for any plugin.
#
#   bash benchmarks/copy-haxe-project.sh DIRECTORY

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
destination="${1:?usage: copy-haxe-project.sh DIRECTORY}"

# The tracked and the not yet added files of one folder, without build output.
copy() {
  git -C "${repository_root}/$1" ls-files -z --cached --others --exclude-standard -- . "${@:2}" |
    (cd "${repository_root}/$1" && xargs -0 tar -cf -) |
    tar -xf - -C "${destination}"
}

# wordpress-hx.json names test/ as a root, so it must exist; the benchmark has no tests of its own.
mkdir -p "${destination}/test"
copy examples/first-vertical ':!src' ':!test' ':!README.md'
copy benchmarks/recipe-cards-haxe
