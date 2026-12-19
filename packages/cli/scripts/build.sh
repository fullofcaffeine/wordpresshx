#!/usr/bin/env bash
set -euo pipefail

# Build the wphx command from this checkout:
#
#   npm --prefix packages/cli run build
#
# The result is packages/cli/build/wphx.js, the file that package.json names
# as the `wphx` bin, with the two directories wphx looks for next to its entry
# file linked beside it:
#
#   build/php-quality -> tooling/php-quality  (PHP quality gate of check/build)
#   build/browser-sdk -> this checkout        (editor and server HXX builds)
#
# The script first installs the pinned inputs that a plugin build needs: the
# Haxe libraries of packages/cli, packages/gutenberg and packages/hxx through
# Lix (with Neko, the first time), reflaxe 4.0.0-beta, the Gutenberg build
# tooling, and the exact PHP quality tools. Only the Haxe libraries of
# packages/cli are needed to compile wphx, so everything else installs in the
# background while Haxe compiles; each install's output is printed when the
# compile ends, and a failed install fails the build. The result runs only
# from this checkout; it is not a package to publish. `npm link` in
# packages/cli puts `wphx` on PATH.

package_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)"
repository_root="$(cd "${package_root}/../.." && pwd -P)"
build_root="${package_root}/build"

for command_name in curl lix node npm php python3; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "building wphx requires ${command_name}" >&2
    exit 1
  fi
done

lix_bin="$(cd "$(dirname "$(command -v lix)")" && pwd -P)"
lix_haxe="${lix_bin}/haxe"
lix_haxelib="${lix_bin}/haxelib"

# The compile needs only the Haxe libraries of packages/cli. `lix download`
# installs them, and first Neko and the Haxe version that .haxerc pins if they
# are missing. The Lix haxe shim calls Haxe's haxelib, even for
# `haxe --version`, and that haxelib needs Neko, which `lix install haxe` does
# not download. So this runs before the check below.
if ! (cd "${package_root}" && bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download); then
  echo "building wphx: lix download in packages/cli failed; it installs Neko, Haxe 4.3.7 and the Haxe libraries of packages/cli" >&2
  exit 1
fi
haxe_version="$(cd "${package_root}" && "${lix_haxe}" --version 2>&1)" || true
if [[ "${haxe_version}" != "4.3.7" ]]; then
  echo "building wphx requires Haxe 4.3.7 through Lix, but haxe --version in packages/cli printed:" >&2
  printf '%s\n' "${haxe_version}" >&2
  exit 1
fi

# Background installs: each writes its output to a numbered log under job_root.
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
job_root="$(mktemp -d "${temporary_parent}/wordpresshx-cli-build.XXXXXX")"
job_names=()
job_pids=()
# On an early exit, let running installs finish: a killed npm ci or Composer
# install could leave a partial node_modules or vendor directory that the next
# build takes for a complete one.
cleanup_jobs() {
  if ((${#job_pids[@]} > 0)); then
    echo "waiting for the background installs to finish" >&2
    wait "${job_pids[@]}" 2>/dev/null || true
  fi
  case "${job_root}" in
    "${temporary_parent}"/wordpresshx-cli-build.*) rm -rf -- "${job_root}" ;;
    *) echo "refusing to remove unexpected build log path" >&2 ;;
  esac
}
trap cleanup_jobs EXIT

# start_job <name> <command>...: run the command in the background.
start_job() {
  local name="$1"
  shift
  echo "${name}: installing in the background"
  "$@" >"${job_root}/${#job_pids[@]}.log" 2>&1 &
  job_names+=("${name}")
  job_pids+=("$!")
}

# finish_jobs: wait for every job, print its output under its name, and fail
# if any job failed.
finish_jobs() {
  local index status failed=0
  for ((index = 0; index < ${#job_pids[@]}; index++)); do
    status=0
    wait "${job_pids[index]}" || status=$?
    echo "--- ${job_names[index]}"
    cat "${job_root}/${index}.log"
    if ((status != 0)); then
      echo "${job_names[index]} failed with exit status ${status}" >&2
      failed=1
    fi
  done
  job_names=()
  job_pids=()
  return "${failed}"
}

# A plugin build needs only the build tooling's "dependencies" (the
# @wordpress/scripts bundler closure); its devDependencies serve the
# repository's own checks. The installer runs npm ci --omit=dev unless a
# completed install of the current package-lock.json is there, so a changed
# lock or an interrupted install is installed again.
start_job "Gutenberg build tooling" \
  bash "${repository_root}/packages/gutenberg/scripts/install-build-tooling.sh"
start_job "PHP quality tools (Composer)" bash "${repository_root}/scripts/php-quality/install.sh"

# The editor and markup builds of `wphx build` need the Haxe libraries of
# packages/gutenberg and packages/hxx (which share some libraries, so they
# download one after the other) and reflaxe 4.0.0-beta.
download_plugin_build_libraries() {
  local library_root
  for library_root in packages/gutenberg packages/hxx; do
    (
      cd "${repository_root}/${library_root}"
      bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
    )
  done
  # wphx looks reflaxe up with the haxelib next to the Lix shim.
  if [[ ! -f "$("${lix_haxelib}" libpath reflaxe:4.0.0-beta 2>/dev/null)haxelib.json" ]]; then
    bash "${repository_root}/scripts/ci/fetch.sh" "${lix_haxelib}" install reflaxe 4.0.0-beta --always --quiet
  fi
}
start_job "Haxe libraries of packages/gutenberg and packages/hxx, and reflaxe" download_plugin_build_libraries

rm -rf -- "${build_root}"
mkdir -p "${build_root}"
compile_status=0
(
  cd "${package_root}"
  "${lix_haxe}" profiles/wphx.hxml -js build/wphx.js
) || compile_status=$?
jobs_status=0
finish_jobs || jobs_status=$?
if ((compile_status != 0)); then
  echo "compiling wphx failed with exit status ${compile_status}" >&2
  exit "${compile_status}"
fi
if ((jobs_status != 0)); then
  exit 1
fi
python3 "${package_root}/scripts/add-node-shebang.py" "${build_root}/wphx.js"
bash "${repository_root}/scripts/php-quality/expose-runtime.sh" "${build_root}"
bash "${repository_root}/scripts/scaffold/expose-browser-sdk.sh" "${build_root}"

echo "Built ${build_root#"${repository_root}/"}/wphx.js"
