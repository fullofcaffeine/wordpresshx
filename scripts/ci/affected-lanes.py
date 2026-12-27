#!/usr/bin/env python3
"""Choose the CI jobs and lanes that a pull request's changed files can affect.

A pull request runs only those (wordpresshx-4uh.19). A push to main, a
merge-queue run and a manual run start every job, so main runs everything
right after each merge. The affected job of .github/workflows/repository.yml
runs this script and passes its two output lines to the other jobs:

  skip=[...]          the jobs to skip, by the name in their `if:`; "haxe"
                      when no lane of the haxe job is affected
  haxe-exclude=[...]  the lanes to leave out of the haxe job's matrix

RULES is the table. Each changed path takes the lanes of the first rule that
matches it. A path that no rule matches runs every lane, so a new file is
covered until a rule names it. The jobs without an `if:` (repository,
security and license-policy) run on every pull request, so the rules name
only the lanes beyond them. In a pattern, `*` matches within one path segment
and `**` matches any number of segments.

The script reads the jobs and haxe lanes from repository.yml. On a pull
request it fails when a rule names a lane that the workflow does not have, or
when the workflow has a lane that no rule names: give a new lane its rules
here.

To see what the commits of a branch would run (uncommitted changes do not count):

  python3 scripts/ci/affected-lanes.py --base origin/main
  python3 scripts/ci/affected-lanes.py docs/README.md scripts/examples/test-quick-start.sh
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from pathlib import Path
from typing import Union

ROOT = Path(__file__).resolve().parents[2]
WORKFLOW = ROOT / ".github/workflows/repository.yml"

# A rule's lanes: names of jobs and haxe lanes, or every lane.
EVERY_LANE = "every lane"
Lanes = Union[tuple[str, ...], str]
NONE: tuple[str, ...] = ()

# The haxe lanes that run scripts/scaffold/test-production.sh. The compiler
# lane runs its markup lane after the compiler checks, and the gutenberg lane
# its content lane.
SCAFFOLD = (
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
)
# The lanes that build or edit Recipe Cards, examples/first-vertical.
RECIPE_CARDS = ("examples", "current-wordpress", "cli", "editor-dev", "dev-bundle-1", "dev-bundle-2", "node-range", "cross-platform")
# The plugin lanes' shared helpers (test-plugin-production.py,
# test-plugin-blocks.py, test-plugin-settings.py and the WordPress and
# Playwright files they load) are imported by every scaffold lane but
# scaffold-editor, which runs only test-editor-entry.py, and project-api, which
# runs only test-project-api.py, by the examples lane,
# and through test-first-vertical.py by the current-wordpress lane and the plugin-costs job.
PLUGIN_HELPER_USERS = tuple(lane for lane in SCAFFOLD if lane not in ("scaffold-editor", "project-api")) + ("examples", "current-wordpress", "plugin-costs")

RULES: tuple[tuple[tuple[str, ...], Lanes], ...] = (
    # Every lane builds on these: the compilers, wphx's sources, its Haxe API
    # and build profiles, server HXX, the Gutenberg sources, CI itself, and
    # the toolchain and dependency pins.
    (
        (
            "compiler/**",
            "packages/cli/src/**",
            "packages/cli/project-api/**",
            "packages/cli/profiles/**",
            "packages/hxx/**",
            "packages/gutenberg/src/**",
            ".github/**",
            "scripts/ci/**",
            "**/.haxerc",
            "**/haxe_libraries/**",
            "**/package.json",
            "**/*lock.json",
            "**/*.lock",
        ),
        EVERY_LANE,
    ),
    # A Markdown file that a test reads: the table of error codes in
    # packages/cli/README.md, which test-project-api.py checks, and the theme
    # commands of docs/themes.md, which test-theme.py runs as they are written.
    (("packages/cli/README.md",), ("scaffold",)),
    (("docs/themes.md",), ("scaffold-theme",)),
    # scripts/scaffold/test-production.sh runs the scaffold lanes, and each
    # lane runs its own scripts.
    (("scripts/scaffold/test-production.sh",), SCAFFOLD),
    (
        ("scripts/scaffold/test-production.py", "scripts/scaffold/test-npm-install.py", "scripts/generated-output-vcs/**"),
        ("scaffold-core",),
    ),
    (("scripts/scaffold/test-plugin-rest.py", "scripts/scaffold/plugin-rest-*"), ("plugins-rest-settings",)),
    (("scripts/scaffold/test-plugin-admin-page.py", "scripts/scaffold/plugin-admin-page-*"), ("plugins-rest-settings",)),
    # The accessibility checks that these lanes load in the browser.
    (("scripts/testing/accessibility.mjs",), ("plugins-rest-settings", "plugins-supports", "examples", "current-wordpress", "scaffold-theme")),
    # The hand-written pages that try those checks: test-plugin-meta-panel.py runs them.
    (("scripts/testing/accessibility-pages-playwright.mjs",), ("plugins-supports",)),
    (("scripts/scaffold/plugin-settings-playwright.mjs",), ("plugins-rest-settings",)),
    # The compiler lane runs the markup lane, the gutenberg lane the content
    # lane, the scaffold lane the queries lane (wordpresshx-b6l).
    (
        (
            "scripts/scaffold/test-plugin-markup.py",
            "scripts/scaffold/test-plugin-markup-*",
            "scripts/scaffold/plugin-markup-*",
        ),
        ("compiler",),
    ),
    (("scripts/scaffold/test-plugin-content.py", "scripts/scaffold/plugin-content-*"), ("gutenberg",)),
    (("scripts/scaffold/test-plugin-queries.py", "scripts/scaffold/plugin-queries-*"), ("scaffold",)),
    (
        (
            "scripts/scaffold/test-plugin-inner-blocks.py",
            "scripts/scaffold/plugin-inner-blocks-*",
            "scripts/scaffold/no-block-directory-mu-plugin.php",
        ),
        ("plugins-nested", "plugins-supports"),
    ),
    (
        ("scripts/scaffold/test-plugin-block-supports.py", "scripts/scaffold/plugin-block-supports-*"),
        ("plugins-supports",),
    ),
    # The lane of the block editor's panels for typed post meta runs in the plugins-supports job.
    (("scripts/scaffold/test-plugin-meta-panel.py", "scripts/scaffold/plugin-meta-panel-*"), ("plugins-supports",)),
    (("scripts/scaffold/test-theme.py", "scripts/scaffold/theme-*"), ("scaffold-theme",)),
    # The theme job also runs the npm package test.
    (("scripts/scaffold/test-npm-packages.py",), ("scaffold-theme",)),
    # The scaffold lane runs it, and test-theme.py takes its URLs to WordPress and Chromium.
    (("scripts/scaffold/test-theme-url-rule.py",), ("scaffold", "scaffold-theme")),
    # packages/cli/scripts/build.sh runs it, so every lane that builds wphx does.
    (("scripts/scaffold/expose-browser-sdk.sh",), EVERY_LANE),
    (
        (
            "scripts/scaffold/test-plugin-*",
            "scripts/scaffold/plugin-*",
            "scripts/scaffold/error*",
            "scripts/scaffold/block-wrapper-oracle*",
            "scripts/scaffold/block-wrapper-oracle/**",
            "scripts/scaffold/widgets-probe-mu-plugin.php",
        ),
        PLUGIN_HELPER_USERS,
    ),
    # wphx's test projects. The scaffold lane checks the formatting of most of
    # them and scans them for untyped Haxe. test-project-api.py builds many:
    # its hooks part in the scaffold lane, its content part in project-api.
    # The other lanes named here run them too.
    (("packages/cli/test/project-api/**",), ("scaffold", "project-api", "examples")),
    (("packages/cli/test/editor-entry/**",), ("scaffold", "scaffold-editor", "examples")),
    (("packages/cli/test/display-requests/**",), ("scaffold", "examples")),
    (
        (
            "packages/cli/test/admin-urls/**",
            "packages/cli/test/hook-adapter/**",
            "packages/cli/test/rest-adapter/**",
            "packages/cli/test/settings-adapter/**",
            "packages/cli/test/uninstall-adapter/**",
            "packages/cli/test/wordpress-api/**",
        ),
        ("scaffold",),
    ),
    (("packages/cli/test/content-adapter/**",), ("scaffold", "project-api")),
    (
        (
            "packages/cli/test/block-roots/**",
            "packages/cli/test/i18n-fallback/**",
            "packages/cli/test/loader-adapter/**",
        ),
        ("project-api",),
    ),
    (("packages/cli/test/plugin-blocks/**", "packages/cli/test/plugin-dynamic-block/**"), PLUGIN_HELPER_USERS),
    (("packages/cli/test/plugin-markup/**",), ("scaffold", "compiler")),
    (("packages/cli/test/rest-client/**", "packages/cli/assets/rest-*"), ("examples", "current-wordpress")),
    (("packages/cli/test/rest-calls/**",), ("examples",)),
    (("packages/cli/test/plugin-inner-blocks/**",), ("scaffold", "plugins-nested", "plugins-supports")),
    (("packages/cli/test/plugin-block-supports/**",), ("scaffold", "plugins-supports")),
    (("packages/cli/test/plugin-meta-panel/**",), ("scaffold", "plugins-supports")),
    (("packages/cli/test/theme/**",), ("scaffold", "project-api", "scaffold-theme")),
    (("packages/cli/test/npm-packages/**",), ("scaffold", "scaffold-theme")),
    (
        (
            "packages/cli/test/browser-source-correlation/**",
            "packages/cli/test/comment-blind/**",
            "packages/cli/test/deflate/**",
            "packages/cli/test/digests/**",
            "packages/cli/test/line-comments/**",
            "packages/cli/test/php-namespace/**",
            "packages/cli/test/plugin-generations/**",
            "packages/cli/test/supported-toolchain/**",
        ),
        ("cli-foundation",),
    ),
    # wphx's checks in packages/cli/scripts. build.sh, test-warm-server.py
    # (which most dev checks and test-plugin-production.py import) and the
    # other shared scripts there have no rule, so they run every lane.
    (("packages/cli/scripts/test-project-api.py",), ("scaffold", "project-api")),
    (
        (
            "packages/cli/scripts/test-admin-pages.py",
            "packages/cli/scripts/test-wordpress-api.py",
            "packages/cli/scripts/plugin-error-codes.py",
        ),
        ("scaffold",),
    ),
    # The AGENTS.md of new projects and the guide that it names: test-agent-instructions.py builds its examples.
    (
        (
            "packages/cli/assets/scaffold-agents-*.md",
            "packages/cli/assets/agent-guide-plugin/*.md",
            "packages/cli/scripts/test-agent-instructions.py",
        ),
        ("plugins-blocks",),
    ),
    # test-display-requests.py, in the scaffold lane, imports test-editor-entry.py.
    (("packages/cli/scripts/test-editor-entry.py",), ("scaffold", "scaffold-editor", "examples", "current-wordpress", "plugin-costs")),
    (("packages/cli/scripts/test-display-requests.py",), ("scaffold", "examples", "current-wordpress", "plugin-costs")),
    (
        (
            "packages/cli/scripts/test-command-line.py",
            "packages/cli/scripts/test-changed-output.py",
            "packages/cli/scripts/test-php-trace.py",
            "packages/cli/scripts/test-wphx-test.py",
            "packages/cli/scripts/test-php-quality-reuse.py",
            "packages/cli/scripts/test-diagnostic-positions.py",
            "packages/cli/test/haxe-report/**",
        ),
        ("cli",),
    ),
    (
        (
            "packages/cli/scripts/test.sh",
            "packages/cli/scripts/test-dev-plugin-generations.py",
            "packages/cli/scripts/*browser-source-correlation*",
            "packages/cli/scripts/create-browser-trace-mutations.py",
            "packages/cli/scripts/check-ownership-haxe.sh",
            "packages/cli/scripts/check-project-haxe.sh",
        ),
        ("cli-foundation",),
    ),
    # test-dev-bundle-reuse.py, whose two parts have a lane each, copies the example with it.
    (("packages/cli/scripts/test-warm-editor.py",), ("editor-dev", "dev-bundle-1", "dev-bundle-2")),
    # The node-range job runs six of the dev checks on newer Node lines.
    (
        ("packages/cli/scripts/test-haxe-client.py", "packages/cli/scripts/test-dev-shutdown.py"),
        ("dev-warm", "node-range"),
    ),
    (
        (
            "packages/cli/scripts/test-dev-doctor.py",
            "packages/cli/scripts/test-dev-unchanged-publish.py",
            "packages/cli/scripts/test-dev-watch-start.py",
        ),
        ("dev-saves", "node-range"),
    ),
    (("packages/cli/scripts/test-dev-comment-saves.py", "packages/cli/scripts/test-dev-block-saves.py", "packages/cli/scripts/test-dev-request-servers.py"), ("dev-saves",)),
    (("packages/cli/scripts/test-dev-bundle-reuse.py",), ("dev-bundle-1", "dev-bundle-2")),
    (("packages/cli/scripts/test-dev-php-quality.py",), ("dev-php", "node-range")),
    (
        (
            "packages/cli/scripts/test-dev-php-probe.py",
            "packages/cli/scripts/test-dev-php-quality-timeout.py",
            "packages/cli/scripts/test-extern-php.py",
            "scripts/php-quality/test-cache.py",
        ),
        ("dev-php",),
    ),
    # The example plugins and their checks. Recipe Cards (first-vertical) is
    # also the project of the README quick start, the Node range and
    # cross-platform builds, and some wphx checks.
    (("scripts/examples/test-quick-start.sh",), ("cli", "node-range")),
    (("scripts/examples/test-node-range.py",), ("node-range", "cross-platform")),
    (("packages/cli/scripts/pack.sh", "packages/cli/scripts/test-package.py"), ("cross-platform",)),
    (("scripts/examples/test-cross-platform-build.py",), ("cross-platform",)),
    # The theme lane runs WP-CLI's make-pot through wp_i18n.py, as the example checks do.
    (("scripts/examples/wp_i18n.py",), ("examples", "current-wordpress", "scaffold-theme", "plugin-costs")),
    # The plugin-costs job measures the benchmark's Recipe Cards and its twin in the site that test-first-vertical.py starts.
    (
        (
            "scripts/examples/test-first-vertical.py",
            "scripts/examples/test-first-vertical-build.py",
            "scripts/examples/first-vertical-wordpress.php",
            # test-first-vertical.py imports it.
            "scripts/examples/test-rest-client.py",
        ),
        ("examples", "current-wordpress", "plugin-costs", "scaffold"),
    ),
    # What only the Recipe Cards check loads; the current-wordpress lane runs it too.
    (
        ("scripts/examples/first-vertical-*", "scripts/examples/recipe-cards-de_DE.po", "scripts/examples/test-first-vertical.sh"),
        ("examples", "current-wordpress"),
    ),
    # The scaffold lane has room for it. It imports test-first-vertical.py.
    (("scripts/examples/test-existing-plugin.py", "scripts/examples/existing-plugin-*", "examples/existing-plugin/**"), ("scaffold",)),
    (
        (
            "scripts/examples/**",
            "scripts/lifecycle/**",
            "scripts/wordpress-options/**",
            "packages/gutenberg/scripts/test-missing-build-package.sh",
        ),
        ("examples",),
    ),
    # test-project-api.py also copies type-matches.php.
    (("scripts/wordpress-hooks/**",), ("examples", "scaffold")),
    # The benchmark in the plugin-costs job has its own copy of the source, and takes the project files from here.
    (("examples/first-vertical/src/**", "examples/first-vertical/test/**"), RECIPE_CARDS),
    (("examples/first-vertical/**",), (*RECIPE_CARDS, "plugin-costs")),
    (("examples/editor-sidebar/**", "examples/todo-data-store-lab/**"), ("examples", "editor-dev")),
    # The Gutenberg package's checks.
    (("packages/gutenberg/scripts/package-source-correlation.py",), ("cli-foundation", "wordpress-runtime")),
    (
        (
            "packages/gutenberg/scripts/test.sh",
            "packages/gutenberg/scripts/verify-browser-profile.mjs",
            "packages/gutenberg/scripts/test-hxx.sh",
            "packages/gutenberg/scripts/test-warm-hxx-profile.py",
            "packages/gutenberg/scripts/verify-hxx*",
            "packages/gutenberg/scripts/test-differential.sh",
            "packages/gutenberg/scripts/verify-differential*",
        ),
        ("gutenberg",),
    ),
    (
        (
            "packages/gutenberg/scripts/install-container-tooling.sh",
            "packages/gutenberg/scripts/*block-metadata*",
            "packages/gutenberg/scripts/*static-block*",
            "packages/gutenberg/scripts/*i18n*",
            "packages/gutenberg/scripts/*assets*",
            "packages/gutenberg/scripts/*data-store*",
            "packages/gutenberg/scripts/*editor*",
            "packages/gutenberg/scripts/*source-correlation*",
        ),
        ("wordpress-runtime",),
    ),
    # Jobs that run one owner's checks.
    (("scripts/semantic-plan/**", "scripts/semantic-collector/**"), ("semantic-plan",)),
    (("scripts/contracts/**", "fixtures/schema-codec/**"), ("contract-schema",)),
    (("scripts/profiles/verify-wp70-release.py",), ("wp70-source",)),
    (("scripts/profiles/verify-gutenberg-forward-23-4.py",), ("gutenberg-forward-source",)),
    (
        ("scripts/profiles/test-profile-diff.py", "scripts/profiles/diff-catalogs.py", "fixtures/profile-diffs/**"),
        ("profile-diff",),
    ),
    (
        (
            "scripts/profiles/test-catalog-generator.sh",
            "scripts/profiles/generate-catalogs.py",
            "scripts/profiles/check-generated-catalogs.py",
            "scripts/profiles/catalog-core-v1.py",
            "scripts/licenses/generate-profile-license-snapshots.py",
        ),
        ("profile-generator",),
    ),
    (("scripts/profiles/validate-profile-schema.py",), ("profile-diff", "profile-generator")),
    (
        (
            "scripts/profiles/test-profile-haxe.sh",
            "scripts/lint/format-haxe-files.sh",
            "scripts/lint/hx-format-guard.sh",
            "scripts/lint/test-format-haxe-files.sh",
            "scripts/php-quality/test-production.sh",
            "scripts/runtime-support/test.sh",
            "scripts/runtime-support/test-php-matrix.sh",
            "scripts/runtime-support/test-runtime.py",
        ),
        ("compiler",),
    ),
    (
        ("scripts/runtime-support/build-fixtures.py", "fixtures/runtime-support-packaging/**"),
        ("compiler", "wordpress-runtime"),
    ),
    (
        (
            "scripts/runtime-support/test-wordpress.sh",
            "scripts/wordpress/test-wait-for-wordpress.sh",
            "scripts/wordpress/test-start-containers.sh",
        ),
        ("wordpress-runtime",),
    ),
    (
        (
            "scripts/ownership/**",
            "fixtures/ownership/**",
            "scripts/dev-loop/**",
            "scripts/project-cli/test-production.*",
        ),
        ("cli-foundation",),
    ),
    (("scripts/determinism/**",), ("scaffold",)),
    # The checks of these lanes scan the ZIPs they build for secrets.
    (("scripts/security/scan-built-zips.py", ".gitleaks.toml"), ("examples", "current-wordpress", "scaffold-theme")),
    # The density count runs in the repository job.
    (("benchmarks/**/*.md", "benchmarks/count-density.py"), NONE),
    (("benchmarks/recipe-cards-php-single/**",), NONE),
    (("benchmarks/**",), ("plugin-costs",)),
    # Only the jobs that every pull request runs read these. The
    # output-context workflow runs scripts/output-context on its own.
    (
        (
            "scripts/check-repository.sh",
            "scripts/security/**",
            "scripts/hooks/**",
            "scripts/beads/**",
            "scripts/lint/test-hx-format-guard.sh",
            "scripts/lint/whitespace-guard.sh",
            "scripts/lint/local-path-guard-staged.sh",
            "scripts/licenses/check-license-policy.py",
            "scripts/licenses/test-license-policy.py",
            "scripts/licenses/test-build-input-inventory.py",
            "packages/gutenberg/scripts/test-install-build-tooling.sh",
            "scripts/output-context/**",
            ".beads/**",
            ".beads-toolchain",
        ),
        NONE,
    ),
    # Test data. A Markdown file in these folders is test data too, so it
    # runs every lane, as a path with no rule does.
    (
        (
            "fixtures/**",
            "examples/*/**",
            "profiles/**",
            "generated/**",
            "LICENSES/**",
            "manifests/**",
            "schemas/**",
            "tooling/**",
            "packages/*/test*/**",
        ),
        EVERY_LANE,
    ),
    # Documentation.
    (("docs/**", "**/*.md"), NONE),
)


def compile_pattern(pattern: str) -> re.Pattern[str]:
    """A path pattern as a regular expression: `*` stays in one segment, `**` spans segments."""
    regex = ""
    index = 0
    while index < len(pattern):
        if pattern.startswith("**/", index):
            regex += "(?:.*/)?"
            index += 3
        elif pattern.startswith("**", index):
            regex += ".*"
            index += 2
        elif pattern[index] == "*":
            regex += "[^/]*"
            index += 1
        else:
            regex += re.escape(pattern[index])
            index += 1
    return re.compile(regex)


COMPILED = tuple((tuple(compile_pattern(pattern) for pattern in patterns), lanes) for patterns, lanes in RULES)


def lanes_for(path: str) -> Lanes:
    """The lanes of the first rule that matches path; every lane when none does."""
    for patterns, lanes in COMPILED:
        if any(pattern.fullmatch(path) for pattern in patterns):
            return lanes
    return EVERY_LANE


def named_lanes() -> set[str]:
    return {lane for _, lanes in RULES if lanes != EVERY_LANE for lane in lanes}


# How repository.yml names its gated jobs and its haxe lanes.
GATE = re.compile(r"contains\(fromJSON\(needs\.affected\.outputs\.skip\), '([a-z0-9-]+)'\)")
HAXE_MATRIX = re.compile(r"^\s+lane: \[([^\]]*)\]\s*$", re.MULTILINE)


def workflow_lanes(text: str) -> tuple[list[str], list[str]]:
    """The gated jobs (without "haxe") and the haxe lanes of a repository.yml text, in their order."""
    jobs = list(dict.fromkeys(GATE.findall(text)))
    matrices = HAXE_MATRIX.findall(text)
    if "haxe" not in jobs or len(matrices) != 1:
        raise SystemExit("affected-lanes: repository.yml must gate the haxe job and list its lanes once as `lane: [...]`")
    haxe = [lane.strip() for lane in matrices[0].split(",") if lane.strip()]
    return [job for job in jobs if job != "haxe"], haxe


def check_table(jobs: list[str], haxe: list[str]) -> None:
    """Fail when the table and the workflow disagree about which lanes exist."""
    universe = set(jobs) | set(haxe)
    named = named_lanes()
    problems = [f"a rule names {lane}, which repository.yml does not have" for lane in sorted(named - universe)]
    problems += [
        f"repository.yml has the lane {lane}, which no rule names; add its rules to RULES"
        for lane in sorted(universe - named)
    ]
    if problems:
        raise SystemExit("affected-lanes: " + "; ".join(problems))


def select(paths: list[str], universe: list[str]) -> set[str]:
    """The lanes that the changed paths can affect."""
    selected: set[str] = set()
    for path in paths:
        lanes = lanes_for(path)
        if lanes == EVERY_LANE:
            return set(universe)
        selected.update(lanes)
    return selected


def outputs(selected: set[str], jobs: list[str], haxe: list[str]) -> tuple[list[str], list[dict[str, str]]]:
    """The skip list and the haxe matrix exclusions for the selected lanes."""
    skip = [job for job in jobs if job not in selected]
    excluded = [lane for lane in haxe if lane not in selected]
    if len(excluded) == len(haxe):
        # A matrix with every lane excluded is an error, so skip the job instead.
        return skip + ["haxe"], []
    return skip, [{"lane": lane} for lane in excluded]


def changed_paths(base: str, cwd: Path = ROOT) -> list[str]:
    """The paths that HEAD changes since its merge base with base, both sides of a rename included."""
    result = subprocess.run(
        ["git", "diff", "--name-only", "--no-renames", f"{base}...HEAD"],
        cwd=cwd,
        text=True,
        capture_output=True,
        check=True,
    )
    return [line for line in result.stdout.splitlines() if line]


def main(argv: list[str] | None = None) -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--event", default="pull_request", help="the GitHub event; only pull_request skips lanes")
    parser.add_argument("--base", help="compare HEAD with its merge base with this revision")
    parser.add_argument("paths", nargs="*", help="changed paths, instead of --base")
    args = parser.parse_args(argv)

    if args.event != "pull_request":
        print(f"{args.event}: every lane runs", file=sys.stderr)
        print("skip=[]")
        print("haxe-exclude=[]")
        return
    if bool(args.base) == bool(args.paths):
        parser.error("give either --base or the changed paths")

    jobs, haxe = workflow_lanes(WORKFLOW.read_text(encoding="utf-8"))
    check_table(jobs, haxe)
    paths = changed_paths(args.base) if args.base else args.paths
    for path in paths:
        lanes = lanes_for(path)
        shown = lanes if lanes == EVERY_LANE else ", ".join(lanes) or "only the jobs every pull request runs"
        print(f"{path}: {shown}", file=sys.stderr)
    universe = jobs + haxe
    selected = select(paths, universe)
    running = ", ".join(lane for lane in universe if lane in selected)
    print(f"runs: {running or 'only the jobs every pull request runs'}", file=sys.stderr)
    print(f"skips: {', '.join(lane for lane in universe if lane not in selected) or 'nothing'}", file=sys.stderr)
    skip, exclude = outputs(selected, jobs, haxe)
    print(f"skip={json.dumps(skip, separators=(',', ':'))}")
    print(f"haxe-exclude={json.dumps(exclude, separators=(',', ':'))}")


if __name__ == "__main__":
    main()
