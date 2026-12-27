#!/usr/bin/env python3
"""Test scripts/ci/affected-lanes.py, which chooses the CI lanes of a pull request.

Every expected lane set below is written by hand from what the lanes run
(.github/workflows/repository.yml and the scripts its steps call), not from
the table. The cases:

- a docs-only change runs only the jobs that every pull request runs;
- a change under compiler/ runs every lane;
- a change to scripts/scaffold/test-theme.py runs the theme lane;
- the project API test runs in the two lanes that run its two parts, the
  editor entry test in its own lane and in the lanes that import it, and
  test-production.sh in every lane that calls it;
- each plugin lane's own script runs in the lane that runs it, and the i18n,
  block.json and static block scripts in the wordpress-runtime job;
- a path that no rule names runs every lane, so the table fails safe;
- Markdown that a test reads, and Markdown in test data, are not docs;
- a renamed file counts at its old path and at its new one;
- the skip list and the matrix exclusions, on a small hand-written workflow;
- the table and the real repository.yml name the same lanes, and a lane
  missing from either side fails the script;
- CI runs every part of the two wphx dev checks that are split into parts;
- a push to main skips nothing.
"""

from __future__ import annotations

import importlib.util
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / "scripts/ci/affected-lanes.py"
sys.path.insert(0, str(ROOT / "scripts/lib"))

import fixture_git  # noqa: E402

spec = importlib.util.spec_from_file_location("affected_lanes", SCRIPT)
if spec is None or spec.loader is None:
    raise SystemExit("cannot load scripts/ci/affected-lanes.py")
affected = importlib.util.module_from_spec(spec)
spec.loader.exec_module(affected)

failures: list[str] = []


def expect(name: str, actual: object, wanted: object) -> None:
    if actual != wanted:
        failures.append(f"{name}: got {actual!r}, want {wanted!r}")


JOBS, HAXE = affected.workflow_lanes((ROOT / ".github/workflows/repository.yml").read_text(encoding="utf-8"))
UNIVERSE = JOBS + HAXE
EVERYTHING = set(UNIVERSE)


def lanes(*paths: str) -> set[str]:
    return affected.select(list(paths), UNIVERSE)


# A docs-only change: nothing beyond repository, security and license-policy.
expect("docs only", lanes("docs/testing-strategy.md", "docs/adr/README.md", "AGENTS.md"), set())
# The compiler is an input of every lane.
expect("compiler", lanes("compiler/reflaxe.php/src/reflaxe/php/PhpCompiler.hx"), EVERYTHING)
# test-production.sh theme runs test-theme.py, in the haxe (scaffold-theme) lane only.
expect("theme script", lanes("scripts/scaffold/test-theme.py"), {"scaffold-theme"})
# haxe (scaffold) runs test-theme-url-rule.py, and test-theme.py imports its URLs.
expect("URL rule", lanes("scripts/scaffold/test-theme-url-rule.py"), {"scaffold", "scaffold-theme"})
expect("URL rule browser script", lanes("scripts/scaffold/theme-url-rule-playwright.mjs"), {"scaffold-theme"})
# test-project-api.py hooks runs in haxe (scaffold), test-project-api.py
# content in haxe (project-api).
expect("project API test", lanes("packages/cli/scripts/test-project-api.py"), {"scaffold", "project-api"})
# haxe (scaffold-editor) runs test-editor-entry.py; test-display-requests.py,
# in haxe (scaffold) and imported by the examples lane's checks, imports it.
expect("editor entry test", lanes("packages/cli/scripts/test-editor-entry.py"), {"scaffold", "scaffold-editor", "examples", "current-wordpress", "plugin-costs"})
# The compiler lane runs its markup lane after the compiler checks, the
# gutenberg lane its content lane.
expect(
    "scaffold gate",
    lanes("scripts/scaffold/test-production.sh"),
    {
        "compiler",
        "gutenberg",
        "scaffold",
        "scaffold-core",
        "plugins-rest-settings",
        "plugins-blocks",
        "plugins-nested",
        "plugins-supports",
        "project-api",
        "scaffold-theme",
        "scaffold-editor",
    },
)
# test-first-vertical.py, test-editor-examples.py and test-theme.py scan their ZIPs with it; its test runs in the
# security job, on every pull request.
for path in ("scripts/security/scan-built-zips.py", ".gitleaks.toml"):
    expect(path, lanes(path), {"examples", "current-wordpress", "scaffold-theme"})
expect("ZIP scan test", lanes("scripts/security/test-scan-built-zips.py"), set())
# No rule names it, so every lane runs.
expect("unknown path", lanes("brand-new/tool.sh"), EVERYTHING)
expect("unknown path among docs", lanes("docs/README.md", "brand-new/tool.sh"), EVERYTHING)

# Paths that run every lane, as the owner's list says.
for path in (
    "packages/cli/src/wordpresshx/cli/WphxMain.hx",
    "packages/cli/project-api/wordpresshx/WordPress.hx",
    "packages/cli/profiles/wphx.hxml",
    "packages/hxx/src/wordpress/hx/hxx/Markup.hx",
    "packages/gutenberg/src/wordpress/hx/gutenberg/block/Block.hx",
    ".github/workflows/repository.yml",
    "scripts/ci/fetch.sh",
    "scripts/lib/upstream_download.py",
    "scripts/lib/parallel_checks.py",
    "scripts/wordpress/start-containers.py",
    "packages/cli/.haxerc",
    "packages/cli/haxe_libraries/genes-ts.hxml",
    "packages/gutenberg/dependency-lock.json",
    "examples/first-vertical/package-lock.json",
    "docker/images.lock.json",
):
    expect(path, lanes(path), EVERYTHING)

# Markdown that is not documentation. The error-code table in
# packages/cli/README.md is checked by test-project-api.py, in the scaffold
# lane, and the commands of docs/themes.md run in the scaffold-theme lane. A README inside a test fixture, a compiler package or the HXX package
# is test or package data, so it runs every lane.
expect("packages/cli/README.md", lanes("packages/cli/README.md"), {"scaffold"})
# The commands of docs/themes.md run as written in test-theme.py, in haxe (scaffold-theme).
expect("theme page", lanes("docs/themes.md"), {"scaffold-theme"})
expect("root README", lanes("README.md"), set())
expect("fixture README", lanes("packages/gutenberg/test/block-metadata-fixture/README.md"), EVERYTHING)
expect("compiler README", lanes("compiler/reflaxe.php/README.md"), EVERYTHING)
expect("hxx README", lanes("packages/hxx/README.md"), EVERYTHING)

# The AGENTS.md of new projects is Markdown whose examples test-agent-instructions.py builds, in haxe (plugins-blocks).
for path in (
    "packages/cli/assets/scaffold-agents-plugin.md",
    "packages/cli/assets/agent-guide-plugin/blocks.md",
    "packages/cli/scripts/test-agent-instructions.py",
):
    expect(path, lanes(path), {"plugins-blocks"})

# One lane's own scripts. The README quick start runs in the cli lane and in
# node-range; the plugin lanes' shared helpers run in every scaffold lane and
# in examples, which imports them.
expect(
    "admin page lane",
    lanes("scripts/scaffold/test-plugin-admin-page.py", "scripts/scaffold/plugin-admin-page-playwright.mjs"),
    {"plugins-rest-settings"},
)
expect(
    "accessibility checks",
    lanes("scripts/testing/accessibility.mjs"),
    {"plugins-rest-settings", "plugins-supports", "examples", "current-wordpress", "scaffold-theme"},
)
expect("the pages that try them", lanes("scripts/testing/accessibility-pages-playwright.mjs"), {"plugins-supports"})
expect("the settings lane's browser script", lanes("scripts/scaffold/plugin-settings-playwright.mjs"), {"plugins-rest-settings"})
expect("other testing scripts", lanes("scripts/testing/reproduce-json-plan-red.sh"), EVERYTHING)
expect("admin page compile errors", lanes("packages/cli/scripts/test-admin-pages.py"), {"scaffold"})
expect("REST lane", lanes("scripts/scaffold/test-plugin-rest.py", "docs/README.md"), {"plugins-rest-settings"})
# haxe (compiler) runs test-production.sh markup, haxe (gutenberg) content,
# haxe (scaffold) checks queries.
expect("markup lane", lanes("scripts/scaffold/test-plugin-markup.py"), {"compiler"})
expect("markup WordPress script", lanes("scripts/scaffold/test-plugin-markup-wordpress.sh"), {"compiler"})
expect("markup fixture", lanes("packages/cli/test/plugin-markup/src/Main.hx"), {"scaffold", "compiler"})
expect("content lane", lanes("scripts/scaffold/test-plugin-content.py"), {"gutenberg"})
expect("queries lane", lanes("scripts/scaffold/test-plugin-queries.py"), {"scaffold"})
# The wordpress-runtime job alone runs the i18n, block.json and static block
# scripts, in full; haxe (gutenberg) runs the HXX and differential scripts.
for path in (
    "packages/gutenberg/scripts/test-i18n.sh",
    "packages/gutenberg/scripts/verify-i18n.py",
    "packages/gutenberg/scripts/test-block-metadata.sh",
    "packages/gutenberg/scripts/test-static-block.sh",
    "packages/gutenberg/scripts/verify-static-block-runtime.mjs",
    "packages/gutenberg/scripts/install-container-tooling.sh",
    "scripts/wordpress/test-start-containers.sh",
):
    expect(path, lanes(path), {"wordpress-runtime"})
for path in ("packages/gutenberg/scripts/test-hxx.sh", "packages/gutenberg/scripts/test-differential.sh"):
    expect(path, lanes(path), {"gutenberg"})
# Their fixtures, and the sources they compile, run every lane.
expect("static block fixture", lanes("packages/gutenberg/test-negative-static-block/save_effect_browser/Main.hx"), EVERYTHING)
expect("quick start", lanes("scripts/examples/test-quick-start.sh"), {"cli", "node-range"})
expect("npm package", lanes("packages/cli/scripts/pack.sh"), {"cross-platform"})
# test-diagnostic-positions.py reads test/haxe-report; packages/cli/scripts/test.sh compiles test/digests.
for path in ("packages/cli/scripts/test-diagnostic-positions.py", "packages/cli/test/haxe-report/Main.hx"):
    expect(path, lanes(path), {"cli"})
for path in ("packages/cli/scripts/test.sh", "packages/cli/test/digests/Main.hx", "scripts/dev-loop/test-production.sh"):
    expect(path, lanes(path), {"cli-foundation"})
expect(
    "plugin helpers",
    lanes("scripts/scaffold/test-plugin-production.py"),
    {
        "compiler",
        "gutenberg",
        "scaffold",
        "scaffold-core",
        "plugins-rest-settings",
        "plugins-blocks",
        "plugins-nested",
        "plugins-supports",
        "scaffold-theme",
        "examples",
        "current-wordpress",
        "plugin-costs",
    },
)
expect("dev check", lanes("packages/cli/scripts/test-dev-watch-start.py"), {"dev-saves", "node-range"})
expect("editor bundle check", lanes("packages/cli/scripts/test-dev-bundle-reuse.py"), {"dev-bundle-1", "dev-bundle-2"})
expect("editor project helper", lanes("packages/cli/scripts/test-warm-editor.py"), {"editor-dev", "dev-bundle-1", "dev-bundle-2"})
expect(
    "Recipe Cards",
    lanes("examples/first-vertical/src/recipe/cards/Site.hx"),
    {"examples", "current-wordpress", "cli", "editor-dev", "dev-bundle-1", "dev-bundle-2", "node-range", "cross-platform"},
)
# The benchmark has its own copy of the source, and builds it with the example's project files.
expect(
    "Recipe Cards' project file",
    lanes("examples/first-vertical/wordpress-hx.json"),
    {"examples", "current-wordpress", "cli", "editor-dev", "dev-bundle-1", "dev-bundle-2", "node-range", "cross-platform", "plugin-costs"},
)
# The plugin-costs job builds the twin and starts the site of test-first-vertical.py; the density count and the page
# about it need no job of their own.
for path in (
    "benchmarks/measure-costs.py",
    "benchmarks/measure-costs-probe.php",
    "benchmarks/copy-haxe-project.sh",
    "benchmarks/recipe-cards-haxe/src/recipe/cards/Site.hx",
    "benchmarks/recipe-cards-php/includes/block.php",
):
    expect(path, lanes(path), {"plugin-costs"})
# test-existing-plugin.py, in the scaffold lane, imports it.
expect("first-vertical check", lanes("scripts/examples/test-first-vertical.py"), {"examples", "current-wordpress", "plugin-costs", "scaffold"})
expect("first-vertical browser check", lanes("scripts/examples/first-vertical-playwright.mjs"), {"examples", "current-wordpress"})
expect("existing-plugin example", lanes("examples/existing-plugin/haxe/src/corner/shop/Offers.hx", "scripts/examples/existing-plugin-wordpress.php"), {"scaffold"})
expect("make-pot helper", lanes("scripts/examples/wp_i18n.py"), {"examples", "current-wordpress", "scaffold-theme", "plugin-costs"})
expect("other example check", lanes("scripts/examples/test-editor-examples.py"), {"examples"})
expect("density benchmark", lanes("benchmarks/README.md", "benchmarks/count-density.py"), set())
# test-warm-server.py is imported by most dev checks and by
# test-plugin-production.py, so it has no narrow rule.
expect("shared dev helper", lanes("packages/cli/scripts/test-warm-server.py"), EVERYTHING)
expect("build.sh helper", lanes("scripts/scaffold/expose-browser-sdk.sh"), EVERYTHING)

# The outputs, on a hand-written workflow with two gated jobs and two lanes.
SMALL = """
jobs:
  semantic-plan:
    if: ${{ !contains(fromJSON(needs.affected.outputs.skip), 'semantic-plan') }}
  haxe:
    if: ${{ !contains(fromJSON(needs.affected.outputs.skip), 'haxe') }}
    strategy:
      matrix:
        exclude: ${{ fromJSON(needs.affected.outputs.haxe-exclude) }}
        lane: [compiler, scaffold-theme]
  node-range:
    if: ${{ !contains(fromJSON(needs.affected.outputs.skip), 'node-range') }}
"""
small_jobs, small_haxe = affected.workflow_lanes(SMALL)
expect("small jobs", (small_jobs, small_haxe), (["semantic-plan", "node-range"], ["compiler", "scaffold-theme"]))
expect(
    "one lane",
    affected.outputs({"scaffold-theme"}, small_jobs, small_haxe),
    (["semantic-plan", "node-range"], [{"lane": "compiler"}]),
)
# A matrix with every lane excluded is an error, so the whole job is skipped.
expect("no lane", affected.outputs(set(), small_jobs, small_haxe), (["semantic-plan", "node-range", "haxe"], []))
expect("everything", affected.outputs({"semantic-plan", "node-range", "compiler", "scaffold-theme"}, small_jobs, small_haxe), ([], []))


def refused(text: str) -> str:
    """The message with which check_table refuses a workflow, or '' when it accepts it."""
    jobs, haxe = affected.workflow_lanes(text)
    try:
        affected.check_table(jobs, haxe)
    except SystemExit as refusal:
        return str(refusal)
    return ""


real = (ROOT / ".github/workflows/repository.yml").read_text(encoding="utf-8")
expect("real workflow", refused(real), "")
# Each part of a split check runs once: the bundle check's in the lane named after it, the warm check's in a step of its own.
sys.path.insert(0, str(ROOT / "packages/cli/scripts"))
bundle_parts = importlib.import_module("test-dev-bundle-reuse").PARTS
expect("bundle check parts", [lane for lane in HAXE if lane.startswith("dev-bundle")], [f"dev-bundle-{part}" for part in bundle_parts])
warm_parts = importlib.import_module("test-warm-server").PARTS
expect("warm check parts", re.findall(r"test-warm-server\.py --part (\d+)", real), [str(part) for part in warm_parts])
with_new_lane = real.replace("lane: [compiler,", "lane: [brand-new, compiler,", 1)
expect("lane without a rule", "repository.yml has the lane brand-new, which no rule names" in refused(with_new_lane), True)
without_dev_php = real.replace(", dev-php]", "]", 1)
expect("rule for a missing lane", "a rule names dev-php, which repository.yml does not have" in refused(without_dev_php), True)

# A rename counts at both paths: moving a compiler file into docs/ runs every lane.
fixture_git.isolate("Affected Lanes Fixture", "affected-lanes@example.invalid")
with tempfile.TemporaryDirectory(prefix="wordpresshx-affected-lanes.") as scratch:
    repository = Path(scratch)

    def git(*arguments: str) -> None:
        subprocess.run(["git", *arguments], cwd=repository, check=True, capture_output=True)

    git("init", "--quiet", "--initial-branch=main")
    (repository / "compiler").mkdir()
    (repository / "compiler/notes.txt").write_text("the same text before and after the move\n", encoding="utf-8")
    git("add", "--all")
    git("-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "base")
    (repository / "docs").mkdir()
    git("mv", "compiler/notes.txt", "docs/notes.txt")
    git("-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "move")
    paths = affected.changed_paths("HEAD^1", cwd=repository)
    expect("rename paths", sorted(paths), ["compiler/notes.txt", "docs/notes.txt"])
    expect("rename lanes", affected.select(paths, UNIVERSE), EVERYTHING)


def run(*arguments: str) -> dict[str, object]:
    result = subprocess.run([sys.executable, str(SCRIPT), *arguments], text=True, capture_output=True, check=True)
    output: dict[str, object] = {}
    for line in result.stdout.splitlines():
        name, _, value = line.partition("=")
        output[name] = json.loads(value)
    return output


# The script's lines for GITHUB_OUTPUT. A push to main skips nothing; a
# docs-only pull request skips every gated job and the whole haxe job.
expect("push", run("--event", "push", "--base", "HEAD^1"), {"skip": [], "haxe-exclude": []})
expect("docs pull request", run("docs/README.md"), {"skip": JOBS + ["haxe"], "haxe-exclude": []})
quick_start = run("scripts/examples/test-quick-start.sh")
expect("quick start skip", quick_start["skip"], [job for job in JOBS if job != "node-range"])
expect("quick start exclude", quick_start["haxe-exclude"], [{"lane": lane} for lane in HAXE if lane != "cli"])

if failures:
    print("\n".join(failures), file=sys.stderr)
    raise SystemExit(f"{len(failures)} affected-lanes expectations failed")
print("affected-lanes: every expectation holds")
