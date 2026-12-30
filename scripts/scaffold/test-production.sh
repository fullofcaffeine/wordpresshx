#!/usr/bin/env bash
set -euo pipefail

# Which lanes to run after the shared setup (tools, downloads and one wphx
# build). The lanes always run in this order:
#   checks    formatting, the strict-type scan, the hooks part of the project
#             API test, the wordpresshx.api and display request tests, a second
#             wphx build that must be byte-identical, an initialized plugin typed by Haxe,
#             the pinned Node image
#   api-content
#             the content part of the project API test: blocks, the editor,
#             markup, themes, post types, reads and translations
#   agents    the AGENTS.md of a new plugin and a new theme, and the guide's
#             pages: their code examples built as projects, their commands,
#             their word limits
#   editor    the editor entry test, the editor half of WordPress.plugin
#   core      site and plugin production checks, npm packages in a project,
#             generated-output integration
#   rest, blocks, nested, supports, panel, settings, admin, markup, content,
#   queries
#             the plugin WordPress lanes ("plugins" names all ten); nested
#             is blocks that hold blocks, supports is typed block supports,
#             panel is the block editor's panels for typed post meta, and
#             admin is an admin page with typed forms, also in Chromium,
#             each in its own WordPress 7.0 site
#   theme     the classic theme written in Haxe, in WordPress 7.0 and Chromium
#   npm       npm packages in the browser code of a plugin
# With no argument every lane runs. CI runs "checks queries", "editor", "core",
# "rest settings admin", "blocks agents", "markup", "content", "nested", "supports panel",
# "api-content" and "theme npm" in eleven parallel jobs, so each check runs exactly
# once and no job nears its timeout. Each lane prints its start and its time.
usage="usage: test-production.sh [all|checks|api-content|agents|editor|core|plugins|rest|blocks|nested|supports|panel|settings|admin|markup|content|queries|theme|npm]..."
selected=" "
for lane in "${@:-all}"; do
  case "${lane}" in
    all) selected+="checks api-content agents editor core rest blocks nested supports panel settings admin markup content queries theme npm " ;;
    plugins) selected+="rest blocks nested supports panel settings admin markup content queries " ;;
    checks | api-content | agents | editor | core | rest | blocks | nested | supports | panel | settings | admin | markup | content | queries | theme | npm) selected+="${lane} " ;;
    *)
      echo "${usage}" >&2
      exit 2
      ;;
  esac
done
selected_lane() {
  [[ "${selected}" == *" $1 "* ]]
}
lane_name=""
lane_started=0
start_lane() {
  lane_name="$1"
  lane_started="${SECONDS}"
  echo "scaffold gate: ${lane_name} started"
}
finish_lane() {
  echo "scaffold gate: ${lane_name} passed in $((SECONDS - lane_started)) s"
}

repository_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd -P)"
package_root="${repository_root}/packages/cli"
temporary_parent="$(cd "${TMPDIR:-/tmp}" && pwd -P)"
test_root="$(mktemp -d "${temporary_parent}/wordpresshx-sdk045-gate.XXXXXX")"
cleanup() {
  case "${test_root}" in
    "${temporary_parent}"/wordpresshx-sdk045-gate.*) rm -rf -- "${test_root}" ;;
    *) echo "refusing to remove unexpected SDK-045 test path" >&2 ;;
  esac
}
trap cleanup EXIT

for command_name in diff docker haxe haxelib lix node npm php python3 realpath; do
  if ! command -v "${command_name}" >/dev/null 2>&1; then
    echo "SDK-045 production scaffold gate requires ${command_name}" >&2
    exit 1
  fi
done
if [[ "$(haxe --version)" != "4.3.7" ]]; then
  echo "SDK-045 production scaffold gate requires host Haxe 4.3.7" >&2
  exit 1
fi
docker info >/dev/null
bash "${repository_root}/scripts/php-quality/install.sh"

lix_command="$(command -v lix)"
lix_haxe="$(cd "$(dirname "${lix_command}")" && pwd -P)/haxe"
if [[ ! -x "${lix_haxe}" ]] || [[ "$(cd "${package_root}" && "${lix_haxe}" --version)" != "4.3.7" ]]; then
  echo "SDK-045 production scaffold gate requires the exact Lix-scoped Haxe shim" >&2
  exit 1
fi
(
  cd "${package_root}"
  bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
)
# The editor build compiles a plugin's browser Haxe with the Gutenberg Genes
# profile and bundles it with the pinned @wordpress/scripts closure.
(
  cd "${repository_root}/packages/gutenberg"
  bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
)
# The markup package compiles server HXX with the pinned tink_hxx parser
# closure and the reflaxe of packages/hxx.
(
  cd "${repository_root}/packages/hxx"
  bash "${repository_root}/scripts/ci/fetch.sh" lix --silent download
)
bash "${repository_root}/packages/gutenberg/scripts/install-build-tooling.sh" --full
# Every lane runs this wphx build.
mkdir -p "${test_root}/runtime-a"
(
  cd "${package_root}"
  "${lix_haxe}" profiles/wphx.hxml -js "${test_root}/runtime-a/index.js"
)
python3 "${package_root}/scripts/add-node-shebang.py" "${test_root}/runtime-a/index.js"
echo "scaffold gate: setup took ${SECONDS} s"

if selected_lane checks; then
  start_lane checks
  haxelib run formatter --check -s "${package_root}/src" -s "${package_root}/project-api" -s "${package_root}/test/project-api" -s "${package_root}/test/hook-adapter" -s "${package_root}/test/rest-adapter" -s "${package_root}/test/plugin-blocks" -s "${package_root}/test/settings-adapter" -s "${package_root}/test/content-adapter" -s "${package_root}/test/uninstall-adapter" -s "${package_root}/test/plugin-markup" -s "${package_root}/test/plugin-dynamic-block" -s "${package_root}/test/npm-packages" -s "${package_root}/test/plugin-inner-blocks" -s "${package_root}/test/plugin-block-supports" -s "${package_root}/test/theme" -s "${package_root}/test/wordpress-api" -s "${package_root}/test/editor-entry" -s "${package_root}/test/display-requests"
  python3 "${package_root}/scripts/test-project-api.py" hooks
  python3 "${package_root}/scripts/test-admin-pages.py"
  # The theme reader's run-time URL check against written verdicts, without WordPress.
  python3 "${repository_root}/scripts/scaffold/test-theme-url-rule.py"
  python3 "${package_root}/scripts/test-wordpress-api.py"
  # Hover, completion, signature help, definitions and usages inside WordPress.plugin, asked as an editor asks,
  # also through only the editor configuration of a new plugin that this wphx writes.
  python3 "${package_root}/scripts/test-display-requests.py" "${test_root}/runtime-a/index.js"

  if ! python3 - \
	"${package_root}/project-api" \
	"${package_root}/src/wordpresshx/cli/closedjson/JsonDocument.hx" \
	"${package_root}/src/wordpresshx/cli/generatedoutput" \
	"${package_root}/src/wordpresshx/cli/scaffold" \
	"${package_root}/src/wordpresshx/cli/WphxMain.hx" \
	"${package_root}/src/wordpresshx/cli/project/CompilerRunner.hx" \
	"${package_root}/src/wordpresshx/cli/project/ProjectBuild.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginAbilityAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginAdminPageAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginArtifactPermissions.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginArtifactLane.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginBlockRender.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginBlockRenderAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginBuildPublisher.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginContentAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginCompilationRegistry.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginEmission.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginEmittedFile.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginEmitter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginHookAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginLockIdentity.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginLockReader.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginMacroInvocation.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginMacroRuntime.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPhpTarget.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPlanReader.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPlanTools.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPhpQuality.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPhpQualityResult.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginProjectBuild.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPrivatePhpProfile.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPrivateRuntime.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPrivateRuntimeCompiler.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginPrivateRuntimeIdentity.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginRestAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginRestClient.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginSettingsAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginUninstallAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/DevelopmentPlan.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/DevelopmentPlanReader.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/DevelopmentPlugin.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/DevelopmentProject.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/ReadinessProbe.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/RunningService.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/WordPressBootstrapAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/WordPressProvider.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/WordPressReloadAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/development/WordPressSite.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginEditorBuild.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginEditorScriptAdapter.hx" \
	"${package_root}/src/wordpresshx/cli/project/PluginMarkupCompiler.hx" \
	"${package_root}/src/wordpresshx/cli/project/ProjectPackages.hx" \
	"${package_root}/src/wordpresshx/cli/project/PackageLicense.hx" \
	"${package_root}/src/wordpresshx/cli/project/ThemeEmitter.hx" \
	"${package_root}/src/wordpresshx/cli/project/ThemePlanReader.hx" \
	"${package_root}/src/wordpresshx/cli/project/ThemeProjectBuild.hx" \
	"${package_root}/test/project-api" \
	"${package_root}/test/hook-adapter" \
	"${package_root}/test/rest-adapter" \
	"${package_root}/test/plugin-blocks" \
	"${package_root}/test/settings-adapter" \
	"${package_root}/test/content-adapter" \
	"${package_root}/test/uninstall-adapter" \
	"${package_root}/test/plugin-markup" \
	"${package_root}/test/plugin-dynamic-block" \
	"${package_root}/test/npm-packages" \
	"${package_root}/test/plugin-inner-blocks" \
	"${package_root}/test/plugin-block-supports" \
	"${package_root}/test/plugin-meta-panel" \
	"${package_root}/test/theme" \
	"${package_root}/test/editor-entry" \
	"${package_root}/test/wordpress-api" <<'PY'
import re
import sys
from pathlib import Path

forbidden = re.compile(r"\b(?:Dynamic|Any|cast|Reflect|untyped)\b")
violations = []
for raw_path in sys.argv[1:]:
    source_path = Path(raw_path)
    candidates = [source_path] if source_path.is_file() else sorted(source_path.rglob("*.hx"))
    for candidate in candidates:
        for line_number, line in enumerate(candidate.read_text(encoding="utf-8").splitlines(), 1):
            if forbidden.search(line):
                violations.append(f"{candidate}:{line_number}:{line}")
if violations:
    print("\n".join(violations))
    raise SystemExit(1)
PY
  then
    echo "SDK-045 scaffold boundary must remain strictly typed" >&2
    exit 1
  fi

  mkdir -p "${test_root}/runtime-b"
  (
    cd "${package_root}"
    "${lix_haxe}" profiles/wphx.hxml -js "${test_root}/runtime-b/index.js"
  )
  python3 "${package_root}/scripts/add-node-shebang.py" "${test_root}/runtime-b/index.js"
  diff -ru "${test_root}/runtime-a" "${test_root}/runtime-b"
fi
# After the diff, which compares the two builds without this link.
bash "${repository_root}/scripts/php-quality/expose-runtime.sh" "${test_root}/runtime-a"

if selected_lane checks; then
  mkdir -p "${test_root}/actual-parent/actual-plugin"
  node "${test_root}/runtime-a/index.js" init plugin \
    --project "${test_root}/actual-parent/actual-plugin" --json >/dev/null
  (
    cd "${test_root}/actual-parent/actual-plugin"
    # Type the bootstrap directly with the inputs WordPress.plugin reads from wphx.
    haxe -cp "${package_root}/project-api" -cp "${repository_root}/packages/build/src" \
      -D wordpress-hx-project-id=actual-plugin -D wordpress-hx-profile=wp70-release \
      -D wordpress-hx-source-roots=src -D "wordpress-hx-plan-output=${test_root}/plugin-plan.json" \
      .wphx/bootstrap/project.hxml
    test -s "${test_root}/plugin-plan.json"
  )

  docker run --rm --network none \
    docker.io/library/node@sha256:b04ce4ae4e95b522112c2e5c52f781471a5cbc3b594527bcddedee9bc48c03a0 \
    node --version | grep -Fx 'v22.17.0' >/dev/null
  finish_lane
fi

if selected_lane api-content; then
  start_lane api-content
  python3 "${package_root}/scripts/test-project-api.py" content
  finish_lane
fi
if selected_lane agents; then
  start_lane agents
  # A copy, because the shared runtime must not expose the browser SDK (test-plugin-blocks.py).
  cp -RP "${test_root}/runtime-a" "${test_root}/runtime-agents"
  bash "${repository_root}/scripts/scaffold/expose-browser-sdk.sh" "${test_root}/runtime-agents"
  python3 "${package_root}/scripts/test-agent-instructions.py" "${test_root}/runtime-agents/index.js"
  finish_lane
fi
if selected_lane editor; then
  start_lane editor
  # The editor half of WordPress.plugin's blocks, compiled with Genes as wphx does.
  python3 "${package_root}/scripts/test-editor-entry.py"
  finish_lane
fi
if selected_lane core; then
  start_lane core
  python3 "${repository_root}/scripts/scaffold/test-production.py" "${test_root}/runtime-a"
  # npm install in a new project and in one from before wordpresshx-khj.1.193.
  python3 "${repository_root}/scripts/scaffold/test-npm-install.py" "${test_root}/runtime-a"
  python3 "${repository_root}/scripts/scaffold/test-plugin-production.py" "${test_root}/runtime-a"
  python3 "${repository_root}/scripts/generated-output-vcs/test-production-integration.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane rest; then
  start_lane rest
  python3 "${repository_root}/scripts/scaffold/test-plugin-rest.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane blocks; then
  start_lane blocks
  python3 "${repository_root}/scripts/scaffold/test-plugin-blocks.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane nested; then
  start_lane nested
  # Blocks that hold blocks, in their own WordPress 7.0 site.
  python3 "${repository_root}/scripts/scaffold/test-plugin-inner-blocks.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane supports; then
  start_lane supports
  # Typed block supports, in their own WordPress 7.0 site.
  python3 "${repository_root}/scripts/scaffold/test-plugin-block-supports.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane panel; then
  start_lane panel
  # Block editor panels for typed post meta, in their own WordPress 7.0 site.
  python3 "${repository_root}/scripts/scaffold/test-plugin-meta-panel.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane settings; then
  start_lane settings
  python3 "${repository_root}/scripts/scaffold/test-plugin-settings.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane admin; then
  start_lane admin
  # An admin page of server HXX with typed forms, in its own WordPress 7.0 site.
  python3 "${repository_root}/scripts/scaffold/test-plugin-admin-page.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane markup; then
  start_lane markup
  python3 "${repository_root}/scripts/scaffold/test-plugin-markup.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane content; then
  start_lane content
  python3 "${repository_root}/scripts/scaffold/test-plugin-content.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane queries; then
  start_lane queries
  python3 "${repository_root}/scripts/scaffold/test-plugin-queries.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane theme; then
  start_lane theme
  python3 "${repository_root}/scripts/scaffold/test-theme.py" "${test_root}/runtime-a"
  finish_lane
fi
if selected_lane npm; then
  start_lane npm
  # A copy, because the shared runtime must not expose the browser SDK (test-plugin-blocks.py).
  cp -RP "${test_root}/runtime-a" "${test_root}/runtime-npm"
  bash "${repository_root}/scripts/scaffold/expose-browser-sdk.sh" "${test_root}/runtime-npm"
  python3 "${repository_root}/scripts/scaffold/test-npm-packages.py" "${test_root}/runtime-npm"
  finish_lane
fi
echo "SDK-045 Haxe-first scaffold gate passed (lanes:${selected% })"
