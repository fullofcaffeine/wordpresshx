#!/usr/bin/env bash
set -euo pipefail

# Test which files scripts/lint/hx-format-guard.sh gives the formatter. The
# formatter follows symbolic links when it walks a folder, and after a local
# CLI build packages/cli/build/browser-sdk links back to the checkout, so the
# guard must give it only files, never a folder that holds such a link. A stub
# `haxelib` first on PATH records the formatter arguments; nothing is
# formatted. Like haxelib on Linux, which starts the formatter through one
# `sh -c` command line, the stub fails with status 127 when its arguments
# take more than 128 KiB (MAX_ARG_STRLEN). The probe repository has a tracked
# file, an untracked file, a tracked file deleted from the working tree, an
# ignored build folder with a Haxe file and a link back to the repository
# root, and 160 untracked files whose paths are long enough (about 900 bytes
# each) to need more than one call.

guard="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)/hx-format-guard.sh"
formatter_version="$(sed -n 's/^readonly formatter_version="\(.*\)"$/\1/p' "${guard}")"
if [[ -z "${formatter_version}" ]]; then
  echo "hx-format-guard test: no formatter_version in ${guard}" >&2
  exit 1
fi

# From a hook, Git exports GIT_DIR and GIT_INDEX_FILE; the probe repository
# must not see them.
while IFS= read -r variable; do
  if [[ -n "${variable}" ]]; then
    unset "${variable}"
  fi
done < <(git rev-parse --local-env-vars)

temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
work="$(mktemp -d "${temporary_parent}/wordpresshx-hx-format-guard.XXXXXX")"
cleanup() {
  case "${work}" in
    "${temporary_parent}"/wordpresshx-hx-format-guard.*) rm -rf -- "${work}" ;;
    *) echo "refusing to remove unexpected temporary path: ${work}" >&2 ;;
  esac
}
trap cleanup EXIT

mkdir -p "${work}/bin"
calls="${work}/haxelib-calls.txt"
: >"${calls}"
cat >"${work}/bin/haxelib" <<STUB
#!/usr/bin/env bash
if [[ "\$*" == "run formatter --help" ]]; then
  echo "Haxe Formatter ${formatter_version}"
  exit 0
fi
line="\$*"
if ((\${#line} > 131072)); then
  exit 127
fi
printf '%s\n' "\$@" >>"${calls}"
STUB
chmod +x "${work}/bin/haxelib"

repository="${work}/repository"
mkdir -p "${repository}/packages/app/src" "${repository}/packages/cli/build"
git -C "${repository}" init -q
printf 'build/\n' >"${repository}/.gitignore"
printf 'class Tracked {}\n' >"${repository}/packages/app/src/Tracked.hx"
printf 'class Deleted {}\n' >"${repository}/packages/app/src/Deleted.hx"
git -C "${repository}" add .gitignore packages
git -C "${repository}" -c user.name=Fixture -c user.email=fixture@example.invalid commit -q -m "add sources"
rm -f "${repository}/packages/app/src/Deleted.hx"
printf 'class Untracked {}\n' >"${repository}/packages/app/src/Untracked.hx"
printf 'class Generated {}\n' >"${repository}/packages/cli/build/Generated.hx"
ln -s ../../.. "${repository}/packages/cli/build/browser-sdk"
# Four folder names of 190 characters: each path stays below macOS's 1,024 bytes.
long_name="$(printf 'long%.0s' $(seq 1 47))xy"
many="packages/app/src/${long_name}/${long_name}/${long_name}/${long_name}"
mkdir -p "${repository}/${many}"
for index in $(seq -w 1 160); do
  printf 'class Generated%s {}\n' "${index}" >"${repository}/${many}/Generated${index}.hx"
done
root="$(git -C "${repository}" rev-parse --show-toplevel)"

if ! output="$(cd "${repository}" && PATH="${work}/bin:${PATH}" bash "${guard}" 2>&1)"; then
  printf '%s\n' "${output}" >&2
  echo "hx-format-guard test: the guard failed." >&2
  exit 1
fi

expected="$(
  {
    printf '%s\n' "${root}/packages/app/src/Tracked.hx" "${root}/packages/app/src/Untracked.hx"
    for index in $(seq -w 1 160); do
      printf '%s\n' "${root}/${many}/Generated${index}.hx"
    done
  } | sort
)"
actual="$({ grep -v -x -e run -e formatter -e -s -e --check "${calls}" || true; } | sort)"
if [[ "${actual}" != "${expected}" ]]; then
  echo "hx-format-guard test: the formatter got the wrong sources." >&2
  echo "--- expected (first 40)" >&2
  printf '%s\n' "${expected}" | head -n 40 >&2
  echo "--- formatter arguments (first 40)" >&2
  head -n 40 "${calls}" >&2
  exit 1
fi

echo "hx-format-guard test passed"
