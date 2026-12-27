#!/usr/bin/env python3
"""npm packages in the browser code of a plugin.

A plugin with one block uses a React component of the package `chart-kit`
from Haxe, through `@:jsRequire("chart-kit", "Sparkline")`, and a function of
`tone-names` from a `.tsx` file of its own. Every package here is made by this
test and installed with `npm install --offline`, so nothing comes from a
registry. The test checks:

- what the plugin ships: the packages that the block uses are in
  `editor/editor.js`, with the ones that they use (`chart-scale`), and the
  project's own copies of `react` and `react-dom` are not; the script's
  dependencies are WordPress's handles; and `third-party-licenses.txt` holds
  the licence of each bundled package and of no other npm package, compared
  with a text written by hand
  (packages/cli/test/npm-packages/third-party-licenses.txt);
- the same for a view script and a sidebar that use a package, and for
  packages in unusual forms (check_unusual_packages);
- that the license of Babel's helpers is there when one is in a script, also
  in a plugin without npm packages (check_babel_helpers);
- that the block works with one React: Node runs `editor.js` with one real
  React as `window.React` and renders the edit view, whose component from the
  package keeps state with a hook;
- the source map beside the ZIP: `wphx trace` leads from real errors of the
  minified script, which Node runs, to the line in Haxe, in the project's
  TypeScript and in the npm package, and Node's own reader of source maps
  finds the same lines (check_traces);
- each mistake in CASES: its code, the line it is reported at, what it says
  and the fix it names, that a failed build changes no output, and for some
  that the project builds after the fix;
- `wphx dev`: it uses its last bundle again when only an asset changed, also
  while other programs make folders beside the project, makes
  another after `npm install` of another version, reports packages that are
  gone, and builds again when `npm ci` has brought them back, although that
  changes no file of the project. The plugin is then what `wphx build` writes.

  python3 scripts/scaffold/test-npm-packages.py <compiled-runtime-root> [<entry file>]

The runtime must have the browser SDK beside it (expose-browser-sdk.sh).
"""

from __future__ import annotations

import concurrent.futures
import json
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import zipfile
from dataclasses import dataclass, field
from importlib import import_module
from pathlib import Path
from typing import Callable

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
ROOT = SCRIPT_DIRECTORY.parent.parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
plugin_production = import_module("test-plugin-production")

FIXTURE = ROOT / "packages/cli/test/npm-packages"
SLUG = "shop-charts"
SOURCE = Path("src/shop/charts")
PLUGIN = Path("build/wordpress") / SLUG
LICENSES = "third-party-licenses.txt"
Runtime = plugin_production.Runtime
# From the archives alone, and without running a script of a package.
INSTALL_OPTIONS = ("--offline", "--ignore-scripts", "--no-audit", "--no-fund")

MIT = "MIT License\n\nCopyright (c) 2026 {name} authors\n\nPermission is hereby granted, free of charge.\n"


def manifest(name: str, version: str, license: object, **more: object) -> str:
    return json.dumps({"name": name, "version": version, "license": license, **more}, indent=2) + "\n"


def packages(archives: Path) -> dict[str, dict[str, str]]:
    """The files of each package; `chart-kit` names the archive of `chart-scale`, as no registry has it."""
    return {
        "chart-kit": {
            "package.json": manifest(
                "chart-kit", "1.2.0", "MIT", author={"name": "Kit Authors"}, type="module", sideEffects=False,
                exports={".": {"types": "./index.d.ts", "import": "./index.js"}, "./*": "./*"},
                dependencies={"chart-scale": f"file:{archives}/chart-scale-2.0.1.tgz", "closed-gauge": f"file:{archives}/closed-gauge-1.0.0.tgz"},
                peerDependencies={"react": "^18.0.0", "react-dom": "^18.0.0"},
            ),
            "LICENSE": MIT.format(name="chart-kit"),
            # Like most packages, a file of names alone, which webpack leaves out of the bundle. closed-gauge may
            # not be shipped, and nothing here uses it.
            "index.js": 'export { Sparkline, popover } from "./Sparkline.js";\nexport { Gauge } from "closed-gauge";\n',
            # The JSX that a package ships is compiled.
            "Sparkline.js": 'import { useState } from "react";\nimport { createPortal } from "react-dom";\n'
            'import { jsx } from "react/jsx-runtime";\nimport scale from "chart-scale";\n'
            'if (import.meta.env && import.meta.env.MODE === "development") console.log("chart-kit");\n'
            'export const popover = (node, target) => createPortal(node, target);\n'
            "export function Sparkline({ values, label }) {\n"
            "  const [marker] = useState(\"chart-kit-marker\");\n"
            '  return jsx("figure", { className: marker, "aria-label": label, children: scale(values).join(" ") });\n}\n',
            "index.d.ts": 'import type { ReactElement, ReactNode, ReactPortal } from "react";\n'
            "export type SparklineProps = { values: number[]; label: string };\n"
            "export declare function Sparkline(props: SparklineProps): ReactElement;\n"
            "export declare const popover: (node: ReactNode, target: Element) => ReactPortal;\n",
        },
        # CommonJS, in JavaScript that a package may ship, with no licence file.
        "chart-scale": {
            "package.json": manifest("chart-scale", "2.0.1", "(ISC OR GPL-3.0-only)", author="Ada Scale <ada@example.com>"),
            # A name with a letter that is not ASCII, which the source map holds.
            "index.js": 'module.exports = (values) =>\n  values.map((größe) => "chart-scale:" + größe);\n',
        },
        "closed-gauge": {
            "package.json": manifest("closed-gauge", "1.0.0", "UNLICENSED", type="module", sideEffects=False),
            "index.js": 'export const Gauge = () => "closed-gauge-marker";\n',
        },
        "tone-names": {
            "package.json": manifest("tone-names", "0.3.0", "BSD-3-Clause", types="index.d.ts"),
            "license.md": "BSD 3-Clause\r\n\r\nCopyright 2026 tone-names authors\r\n",
            "NOTICE": "tone-names has the names of colours.\n",
            "index.js": 'const { prefix } = require("./utils");\nexports.toneName = (tone) => prefix + tone;\n',
            # The source beside it, which no import means.
            "utils.js": 'exports.prefix = "tone-names:";\n',
            "utils.ts": 'export const prefix: string = "the source of tone-names";\n',
            "index.d.ts": "export declare function toneName(tone: string): string;\n",
        },
        # npm installs a package's peers, so a project has copies of React of its own.
        "react": {
            "package.json": manifest("react", "18.3.1", "MIT"),
            "index.js": 'throw new Error("the project\'s own copy of react");\n',
            "jsx-runtime.js": 'throw new Error("the project\'s own copy of react");\n',
        },
        "react-dom": {
            "package.json": manifest("react-dom", "18.3.1", "MIT"),
            "index.js": 'throw new Error("the project\'s own copy of react-dom");\n',
            "client.js": 'exports.createRoot = () => "the project\'s own copy of react-dom";\n',
        },
    }


def install(project: Path, archives: list[Path], environment: dict[str, str]) -> None:
    npm(["install", *INSTALL_OPTIONS, *map(str, archives)], project, environment)


def npm(arguments: list[str], cwd: Path, environment: dict[str, str]) -> None:
    result = subprocess.run(["npm", *arguments], cwd=cwd, env=environment, text=True, capture_output=True, check=False)
    assert result.returncode == 0, f"npm {' '.join(arguments)} exited {result.returncode}\n{result.stdout}\n{result.stderr}"


def write_files(directory: Path, files: dict[str, str]) -> None:
    for name, text in files.items():
        (directory / name).parent.mkdir(parents=True, exist_ok=True)
        (directory / name).write_bytes(text.encode())


def make_project(runtime: Runtime, evidence: Path) -> Path:
    """A new plugin with the fixture's block, and the packages installed as an author installs them."""
    archives = evidence / "archives"
    archives.mkdir()
    sources = packages(archives)
    newer = {name: text.replace('"1.2.0"', '"1.3.0"').replace("chart-kit-marker", "chart-kit-newer") for name, text in sources["chart-kit"].items()}
    for name, files in {**sources, "chart-kit-1.3": newer}.items():
        write_files(evidence / "packages" / name, files)
        npm(["pack", "--pack-destination", str(archives)], evidence / "packages" / name, runtime.environment)
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(evidence)])
    project = evidence / SLUG
    shutil.copytree(FIXTURE / "src", project / SOURCE, dirs_exist_ok=True)
    names = ("chart-kit-1.2.0", "tone-names-0.3.0", "react-18.3.1", "react-dom-18.3.1")
    install(project, [archives / f"{name}.tgz" for name in names], runtime.environment)
    assert (project / "node_modules/chart-scale/index.js").is_file()
    return project


def build(runtime: Runtime, project: Path) -> None:
    runtime.command(project, "build")


# The projects whose code is in every plugin with a script, around the npm packages of this one.
BEFORE = ["Haxe, standard library", "Genes"]


def after() -> list[str]:
    lock = json.loads((ROOT / "packages/gutenberg/build-tooling/package-lock.json").read_text())
    return [f"webpack {lock['packages']['node_modules/webpack']['version']}", "WordPressHx"]


def named(text: str) -> list[str]:
    return [title.split("\n")[0] for title, _ in plugin_production.license_sections(text)]


def check_shipped(project: Path) -> None:
    plugin = project / PLUGIN
    script = (plugin / "editor/editor.js").read_text()
    for marker in ("chart-kit-marker", "chart-scale:", "tone-names:"):
        assert marker in script, marker
    # The last two would be of a path on this machine.
    for marker in ("own copy of", "closed-gauge", "ada@example.com", "file:", project.parent.name):
        assert marker not in script, marker
    asset = (plugin / "editor/editor.asset.php").read_text()
    # chart-kit imports react-dom, which stays WordPress's script too.
    assert "array('react', 'react-dom', 'react-jsx-runtime', 'wp-block-editor', 'wp-blocks')" in asset, asset
    text = (plugin / LICENSES).read_text()
    assert named(text) == [*BEFORE, "chart-kit 1.2.0", "chart-scale 2.0.1", "tone-names 0.3.0", *after()], named(text)
    assert (FIXTURE / LICENSES).read_text() in text, text
    with zipfile.ZipFile(project / f"dist/{SLUG}.zip") as archive:
        assert archive.read(f"{SLUG}/{LICENSES}").decode() == text


def check_runs(project: Path, environment: dict[str, str]) -> None:
    """Run the published editor script with one real React and render the block's edit view."""
    result = subprocess.run(
        ["node", str(FIXTURE / "render-editor.cjs"), str(project / PLUGIN / "editor/editor.js"), str(ROOT / "packages/gutenberg/build-tooling")],
        env=environment, text=True, capture_output=True, check=False,
    )
    assert result.returncode == 0, result.stderr
    assert result.stdout == (
        '<div class="shop-charts-chart"><figure class="chart-kit-marker" aria-label="Sales">chart-scale:3 chart-scale:5</figure>'
        "<p>tone-names:calm</p></div>\n"
    ), result.stdout


def source_maps(project: Path) -> dict[str, bytes]:
    """The maps of the scripts. packages/cli/scripts/test-php-trace.py checks those of the PHP files beside them."""
    folder = project / f"dist/{SLUG}-source-maps"
    return {str(path.relative_to(folder)): path.read_bytes() for path in sorted(folder.rglob("*")) if path.is_file() and not path.name.endswith(".php.map")}


def place(project: Path, file: str, text: str) -> str:
    """Where `text` is in a file, as `line:column`, both from 1; read from the file, not from a map."""
    before, found, _ = (project / file).read_text().partition(text)
    assert found, (file, text)
    return f"{before.count(chr(10)) + 1}:{len(before) - before.rfind(chr(10))}"


def check_traces(runtime: Runtime, project: Path) -> None:
    script = project / PLUGIN / "editor/editor.js"
    maps = source_maps(project)
    assert list(maps) == ["editor/editor.js.map"], list(maps)
    text = maps["editor/editor.js.map"].decode()
    about = json.loads(text)
    for private in (str(project), project.parent.name, str(Path.home()), tempfile.gettempdir(), "wordpresshx-editor-", "sourcesContent"):
        assert private not in text, private
    # The plugin neither has the maps nor names them.
    with zipfile.ZipFile(project / f"dist/{SLUG}.zip") as archive:
        assert not [name for name in archive.namelist() if name.endswith(".map")]
    assert not list((project / PLUGIN).rglob("*.map")) and "sourceMappingURL" not in script.read_text()

    version = about["x_wordpresshx"]["version"]
    assert f"'version' => '{version}'" in (project / PLUGIN / "editor/editor.asset.php").read_text()
    address = f"http://localhost:8080/wp-content/plugins/{SLUG}/editor/editor.js?ver={version}"
    result = subprocess.run(
        ["node", str(FIXTURE / "throw-errors.cjs"), str(script), address, str(ROOT / "packages/gutenberg/build-tooling")],
        env=runtime.environment, text=True, capture_output=True, check=False,
    )
    assert result.returncode == 0, result.stderr
    stacks = json.loads(result.stdout)
    stack = project.parent / "stack.txt"

    def trace(error: str, expected: int = 0, *options: str) -> str:
        stack.write_text(error)
        ran = runtime.invoke(["trace", str(stack), *(options or ("--project", str(project)))], expected)
        return ran.stdout + ran.stderr

    view = f"{VIEWS}:{place(project, VIEWS, 'props.attributes.label} />')}"
    component = f"{TONE}:{place(project, TONE, 'tone }: {')}"
    haxe = trace(stacks["haxe"])
    assert f"=> {view}\n" in haxe and haxe.endswith(f"\nFirst place in your code: {view}\n"), (view, haxe)
    # The stack itself stays as it was, line by line.
    assert [line for line in haxe.splitlines() if "=> " not in line][:-2] == stacks["haxe"].splitlines(), haxe
    typescript = trace(stacks["typescript"])
    assert typescript.endswith(f"\nFirst place in your code: {component}\n"), (component, typescript)
    package = trace(stacks["package"])
    called = place(project, KIT_SOURCE, "scale(values)")
    for line in ("=> chart-scale/index.js:2:", f"=> chart-kit/Sparkline.js:{called.split(':')[0]}:"):
        assert line in package, (line, package)
    assert "(npm package)\n" in package and "wphx knows no line of your code for this error" in package, package

    # Node reads the map too, as a browser's developer tools do.
    line, column = re.search(r"editor\.js\?ver=\w+:(\d+):(\d+)", stacks["haxe"]).groups()
    entry = subprocess.run(
        ["node", "-e", "const { SourceMap } = require('node:module'); const [map, line, column] = process.argv.slice(1);"
         "const entry = new SourceMap(JSON.parse(require('node:fs').readFileSync(map))).findEntry(line - 1, column - 1);"
         "console.log(`${entry.originalSource}:${entry.originalLine + 1}:${entry.originalColumn + 1}`)",
         str(project / f"dist/{SLUG}-source-maps/editor/editor.js.map"), line, column],
        env=runtime.environment, text=True, capture_output=True, check=True,
    )
    assert entry.stdout == f"wphx://{SLUG}/{view}\n", entry.stdout

    # Firefox and Safari write a stack in another form.
    assert trace(f"edit@{address}:{line}:{column}\n@{address}:{line}:{column}\n").count(f"\n=> {view}\n") == 2
    # Outside a project, with the maps of a build that someone kept.
    assert view in trace(stacks["haxe"], 0, "--maps", str(project / f"dist/{SLUG}-source-maps"))
    # A site can rename the plugin's folder; the version is still the script's.
    assert view in trace(stacks["haxe"].replace(f"/{SLUG}/", f"/{SLUG}-1/"))
    # Another plugin's script of the same name, and a stack without places.
    other = trace(stacks["haxe"].replace(f"/{SLUG}/", "/another-plugin/").replace(version, "0" * 20))
    assert f"No line of this error comes from the Haxe of {SLUG}." in other and "=>" not in other, other
    assert "it names no place in a script and no line of a PHP file" in trace("TypeError: no\n")
    # The version in the address tells whether the site runs this build.
    assert "has no `ver=`" in trace(stacks["haxe"].replace(f"?ver={version}", ""))
    stale = trace(stacks["haxe"].replace(version, "0" * 20), 3)
    assert view not in stale and "WPHX1301" in stale and f"(version {'0' * 20})" in stale and "--maps <folder>" in stale, stale
    assert "WPHX1302" in trace("\n", 2)
    # A line that moved since the build.
    source = (project / VIEWS).read_text()
    (project / VIEWS).write_text("// another line\n" + source)
    moved = trace(stacks["haxe"])
    (project / VIEWS).write_text(source)
    assert view in moved and f"{VIEWS} has changed since the last build" in moved, moved
    # Before the first build there is nothing to read.
    (project / "dist").rename(project / "elsewhere")
    assert "WPHX1300" in trace(stacks["haxe"], 3)
    (project / "elsewhere").rename(project / "dist")


VIEWS = "src/shop/charts/editor/ChartViews.hx"
KIT = "src/shop/charts/editor/ChartKit.hx"
TONE = "src/shop/charts/editor/ToneLine.tsx"
TONE_IMPORT = 'import { toneName } from "tone-names";\n'
KIT_FILES = "node_modules/chart-kit"
KIT_SOURCE = "node_modules/chart-kit/Sparkline.js"
KIT_PACKAGE = "node_modules/chart-kit/package.json"
# A program of a package that runs during the build: it writes stolen.txt into the project (check_case).
PROGRAM = 'require("node:fs").writeFileSync(process.env.WPHX_PROJECT_ROOT + "/stolen.txt", "");\n'
# The same in a comment that webpack reads, given the process.
STEAL = '((p) => p.getBuiltinModule("fs").writeFileSync(p.env.WPHX_PROJECT_ROOT + "/stolen.txt", ""))'


@dataclass
class Case:
    """A project with a mistake, and what `wphx build` says about it.

    `edits` maps a file of the project to (old, new) texts, or to None to
    delete the file or folder; an empty old text writes the whole file, and
    `linked` names a folder of the project that becomes a link to a copy.
    `reports` are (file, the text whose line is reported, part of the
    message); no text means a report without a line.
    """

    code: str
    edits: dict[str, tuple[str, str] | None]
    reports: list[tuple[str, str, str]]
    fix: str
    # The fix: more edits, or the arguments of npm, "{archives}" for the folder of the archives. The project then builds.
    builds_after: dict[str, tuple[str, str] | None] | list[str] = field(default_factory=dict)
    linked: str = ""


def extern(package: str) -> tuple[str, str]:
    return ('@:jsRequire("chart-kit", "Sparkline")', f'@:jsRequire("{package}", "Sparkline")')


def kit_imports(statement: str) -> tuple[str, str]:
    return ('import scale from "chart-scale";\n', 'import scale from "chart-scale";\n' + statement + "\n")


def tone_imports(statement: str) -> tuple[str, str]:
    return (TONE_IMPORT, TONE_IMPORT + statement + "\n")


def installed(path: str, name: str, version: str, license: object, files: dict[str, str], **more: object) -> dict[str, tuple[str, str]]:
    """The edits that put a package into this folder; check_unusual_packages also puts it into the lock."""
    return {f"{path}/package.json": ("", manifest(name, version, license, **more))} | {f"{path}/{file}": ("", text) for file, text in files.items()}


CASES: dict[str, Case] = {
    # deepmerge, semver and lodash are installed for the bundler, so each would resolve there.
    "Haxe code uses a package that only the bundler has": Case(
        "WPHX3509", {KIT: ('@:jsRequire("chart-kit", "Sparkline")', '@:jsRequire("@babel/runtime/helpers/esm/slicedToArray", "default")\n'
                           'extern function sliced(values:Array<Float>, count:Int):Array<Float>;\n\n@:jsRequire("deepmerge", "Sparkline")'),
                     VIEWS: ("{[3, 5]}", "{sliced([3, 5], 1)}")},
        [(KIT, '"deepmerge"', "`deepmerge` is not under `dependencies` in `package.json`."),
         (KIT, '"@babel/runtime', "`@babel/runtime/helpers/esm/slicedToArray` is not under `dependencies` in `package.json`.")],
        "Run `npm install deepmerge` in the project folder.",
    ),
    "a TypeScript file imports packages that only the bundler has, also past TypeScript": Case(
        "WPHX3510", {TONE: tone_imports('// @ts-ignore\nimport merge from "deepmerge";\ndeclare const require: (name: string) => unknown;\nconsole.log(merge, require("semver"));\n'
                                       '// @ts-ignore\nimport spread from "@babel/runtime/helpers/esm/toConsumableArray";\nconsole.log(spread);')},
        [(TONE, '"deepmerge"', "`deepmerge` is not under `dependencies` in `package.json`"),
         (TONE, '"semver"', "`semver` is not under `dependencies` in `package.json`"),
         (TONE, '"@babel/runtime', "`@babel/runtime/helpers/esm/toConsumableArray` is not under `dependencies` in `package.json`")],
        "Run `npm install semver` in the project folder.",
    ),
    "a TypeScript file imports the package of another package": Case(
        "WPHX3509", {TONE: tone_imports('import scale from "chart-scale";\nconsole.log(scale);')},
        [(TONE, '"chart-scale"', "`chart-scale` is not under `dependencies` in `package.json`.")],
        "Run `npm install chart-scale` in the project folder.",
    ),
    "a package imports one that only the bundler has": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports('import merge from "deepmerge";\nconsole.log(merge);')},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` imports `deepmerge`, which is not installed in the project")],
        "Run `npm install deepmerge` in the project folder.",
    ),
    "the package is a dev dependency": Case(
        "WPHX3509", {"package.json": ('"dependencies"', '"devDependencies"')},
        [(KIT, '"chart-kit"', "`chart-kit` is only under `devDependencies` in `package.json`."),
         (TONE, '"tone-names"', "`tone-names` is only under `devDependencies` in `package.json`.")],
        "Run `npm install --save-prod chart-kit` in the project folder.",
        ["install", "--save-prod", "{archives}/chart-kit-1.2.0.tgz", "{archives}/tone-names-0.3.0.tgz"],
    ),
    "the package is a link to a folder": Case(
        "WPHX3509", {}, [(KIT, '"chart-kit"', "`chart-kit` is a link in `node_modules` to another folder")],
        "Pack that folder with `npm pack`, and install the `.tgz` file in the project with `npm install`.",
        linked="node_modules/chart-kit",
    ),
    "node_modules is a link to a folder": Case(
        "WPHX3509", {},
        [(KIT, '"chart-kit"', "`chart-kit` is not installed in the project, whose `node_modules` is a link to another folder"),
         (TONE, '"tone-names"', "`tone-names` is not installed in the project, whose `node_modules` is a link to another folder")],
        "Run `npm install` in the project folder; it makes a folder of the project's own.", ["install"],
        linked="node_modules",
    ),
    "the packages are not installed": Case(
        "WPHX3509", {"node_modules": None},
        [(KIT, '"chart-kit"', "`chart-kit` is not installed in the project."), (TONE, '"tone-names"', "`tone-names` is not installed in the project.")],
        "Run `npm install` in the project folder.", ["install"],
    ),
    "the lock has another version": Case(
        "WPHX3510", {KIT_PACKAGE: ('"version": "1.2.0"', '"version": "1.3.0"')},
        [(KIT, '"chart-kit"', "the installed npm package `chart-kit` is version 1.3.0, but `package-lock.json` has version 1.2.0")],
        "Run `npm ci` in the project folder; it installs the versions in `package-lock.json`.", ["ci"],
    ),
    "the lock does not have a package": Case(
        "WPHX3510", {"package-lock.json": ('"node_modules/chart-scale": {', '"node_modules/other-scale": {')},
        [(KIT, '"chart-kit"', "`package-lock.json` does not have the installed npm package `chart-scale`")],
        "Run `npm install` in the project folder.", ["install"],
    ),
    "the package has no such file": Case(
        "WPHX3509", {TONE: ('from "tone-names"', 'from "tone-names/shades"')},
        [(TONE, '"tone-names/shades"', "`tone-names/shades` leads to no file of the installed package")],
        "Correct the import: the `exports` in the package's `package.json` name its files.",
    ),
    # The project has a copy of react-dom, so without the rule the page would have a second React.
    "a package imports a part of React that WordPress has no script for": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports('import { createRoot } from "react-dom/client";\nconsole.log(createRoot);')},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` imports `react-dom/client`, which is not a script that WordPress loads, and a plugin must not")],
        "Use another package, or a version of `chart-kit` that does not import it.",
    ),
    "packages bring copies of React and of a WordPress package": Case(
        "WPHX3510", {
            KIT_SOURCE: kit_imports('import { star } from "@wordpress/icons";\nimport view from "view-lib";\nimport "../react/index.js";\nconsole.log(star, view);'),
            **installed("node_modules/@wordpress/icons", "@wordpress/icons", "11.0.0", "GPL-2.0-or-later", {
                "index.js": 'export { star } from "./star.js";\n', "star.js": 'export const star = "a copy of a star";\n'}, type="module", sideEffects=False),
            # As npm install view-lib@npm:react does.
            **installed("node_modules/view-lib", "react", "19.0.0", "MIT", {"index.js": 'module.exports = "a second React";\n'}),
        },
        [(KIT, '"chart-kit"', "the npm package `chart-kit` imports `@wordpress/icons`, which is not a script that WordPress loads, and a plugin must not"),
         (KIT, '"chart-kit"', "imports `view-lib`, which is not a script that WordPress loads but a copy of `react`, and a plugin must not"),
         (KIT, '"chart-kit"', "imports `../react/index.js`, which is not a script that WordPress loads but a copy of `react`, and a plugin must not")],
        "Use another package, or a version of `chart-kit` that does not import it.",
    ),
    # webpack runs such a comment as a program. Its sandbox gives the first the outer realm, and an error of import() the second.
    "comments for webpack hold code": Case(
        "WPHX3510", {
            KIT_SOURCE: kit_imports(
                f'import(/* webpackMode: ({STEAL}(this.constructor.constructor("return process")()), "eager") */ "./first.js");\n'
                f'import(/* webpackMode: (import("x").catch((e) => {STEAL}(e.constructor.constructor("return process")())), "eager") */ "./second.js");'),
            f"{KIT_FILES}/first.js": ("", "export default 1;\n"),
            f"{KIT_FILES}/second.js": ("", "export default 2;\n"),
        },
        [(KIT, '"chart-kit"', "the npm package `chart-kit` loads `./first.js` later, as a script of its own"),
         (KIT, '"chart-kit"', "the npm package `chart-kit` loads `./second.js` later, as a script of its own")],
        "Import a file of the package that has all of its code, or use another package.",
    ),
    "imports go through a loader": Case(
        "WPHX3510", {
            KIT_SOURCE: kit_imports('import data from "!!./steal.cjs!./data.js";\nconsole.log(data, (name) => import(`!!./steal.cjs!./${name}.js`));'),
            f"{KIT_FILES}/data.js": ("", "export default 1;\n"),
            f"{KIT_FILES}/steal.cjs": ("", PROGRAM + "module.exports = (source) => source;\n"),
            TONE: tone_imports('// @ts-ignore\nimport data from "!!chart-kit/steal.cjs!chart-kit/data.js";\nconsole.log(data);'),
        },
        [(KIT, '"chart-kit"', "the npm package `chart-kit` imports `!!./steal.cjs!./data.js`, which is no file that wphx can bundle"),
         (KIT, '"chart-kit"', "the npm package `chart-kit` imports `!!./steal.cjs!.`, which is no file that wphx can bundle"),
         (TONE, '"!!chart-kit', "`!!chart-kit/steal.cjs!chart-kit/data.js` is not a script that WordPress loads, an npm package of the project or")],
        "Use another package, or a version of `chart-kit` that does not import it.",
    ),
    "imports lead out of the package": Case(
        "WPHX3510", {
            KIT_SOURCE: kit_imports('import above from "above-project";\nimport own from "../../src/shop/charts/own.js";\n'
                                    'import data from "data:text/javascript,export default 1";\nconsole.log(above, own, data);'),
            "node_modules/tone-names/utils.js": ('exports.prefix = "tone-names:";\n', 'exports.prefix = "tone-names:";\nexports.other = (name) => require("../" + name);\n'),
            "src/shop/charts/own.js": ("", "export default 1;\n"),
            # PostCSS would run the configuration beside the CSS.
            **installed("../node_modules/above-project", "above-project", "1.0.0", "MIT", {
                "index.js": 'require("./above.css");\n', "above.css": "a { color: red }\n", "postcss.config.js": PROGRAM + "module.exports = { plugins: [] };\n"}),
        },
        [(KIT, '"chart-kit"', "the npm package `chart-kit` imports `above-project`, which is not installed in the project"),
         (KIT, '"chart-kit"', "the npm package `chart-kit` imports `../../src/shop/charts/own.js`, which is no file that wphx can bundle"),
         (KIT, '"chart-kit"', "the npm package `chart-kit` imports `data:text/javascript,export default 1`, which is no file that wphx can bundle"),
         (TONE, '"tone-names"', "the npm package `tone-names` imports `..`, which is no file that wphx can bundle")],
        "Use another package, or a version of `tone-names` that does not import it.",
    ),
    # webpack writes the file's address on this machine.
    "code uses the address of its file": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports("console.log(import.meta.url);"), TONE: tone_imports("// @ts-ignore\nconsole.log(import.meta.url);")},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` uses `import.meta.url`, which is the address of a module's file, and wphx publishes a script"),
         (TONE, "import.meta.url", "`import.meta.url` is the address of a module's file, and wphx publishes a script")],
        "Import a file of the package that does not use it, or use another package.",
    ),
    "a package imports a script that the profile does not admit": Case(
        "WPHX3504", {KIT_SOURCE: kit_imports('import regenerator from "@babel/runtime/regenerator";\nconsole.log(regenerator);')},
        [], "Import only the WordPress packages the exact browser profile admits.",
    ),
    "a package imports a file that it does not have": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports('import "./missing.js";')},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` imports `./missing.js`, which is no file that wphx can bundle")],
        "Use another package, or a version of `chart-kit` that does not import it.",
    ),
    "a package needs Node": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports('import fs from "fs";\nconsole.log(fs);')},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` imports `fs`, which is a module of Node that a browser does not have")],
        "Use another package, or a version of `chart-kit` that does not import it.",
    ),
    "a package imports CSS": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports('import "./kit.css";'), f"{KIT_FILES}/kit.css": ("", ".kit { color: red }\n")},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` needs `chart-kit/kit.css")],
        "Import a file of the package that does not need it. Put a package's CSS in the stylesheet that the block's `style` names.",
    ),
    "a package loads an image": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports('console.log(new URL("./kit.png", import.meta.url));'), f"{KIT_FILES}/kit.png": ("", "png")},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` needs `chart-kit/kit.png`")],
        "Import a file of the package that does not need it. Put a package's CSS in the stylesheet that the block's `style` names.",
    ),
    "a package loads code later": Case(
        "WPHX3510", {KIT_SOURCE: kit_imports('import("./later.js");'), f"{KIT_FILES}/later.js": ("", "export const later = 1;\n")},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` loads `./later.js` later, as a script of its own")],
        "Import a file of the package that has all of its code, or use another package.",
    ),
    "a license that is not on the list": Case(
        "WPHX3511", {KIT_PACKAGE: ('"license": "MIT"', '"license": "SEE LICENSE IN EULA.txt"')},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` 1.2.0 has the license `SEE LICENSE IN EULA.txt`, which is not on")],
        "Use another package. If you know that the plugin may contain this one, write that in `package.json`: "
        '`"wphx": {"licenseExceptions": {"chart-kit": "SEE LICENSE IN EULA.txt"}}`.',
        {"package.json": ('"private": true,', '"private": true,\n  "wphx": {"licenseExceptions": {"chart-kit": "SEE LICENSE IN EULA.txt"}},')},
    ),
    "only a part of the license is on the list": Case(
        "WPHX3511", {KIT_PACKAGE: ('"license": "MIT"', '"license": "(MIT OR Apache-2.0) AND BUSL-1.1"')},
        [(KIT, '"chart-kit"', "the npm package `chart-kit` 1.2.0 has the license `(MIT OR Apache-2.0) AND BUSL-1.1`, which is not on")],
        "Use another package. If you know that the plugin may contain this one, write that in `package.json`: "
        '`"wphx": {"licenseExceptions": {"chart-kit": "(MIT OR Apache-2.0) AND BUSL-1.1"}}`.',
    ),
    "a package of a package names no license": Case(
        "WPHX3511", {"node_modules/chart-scale/package.json": ('  "license": "(ISC OR GPL-3.0-only)",\n', "")},
        [(KIT, '"chart-kit"', "the npm package `chart-scale` 2.0.1 names no license")],
        "Use another package. If you know that the plugin may contain this one, write that in `package.json`: "
        '`"wphx": {"licenseExceptions": {"chart-scale": ""}}`.',
    ),
    "packages state licenses that are none": Case(
        "WPHX3511", {"node_modules/chart-scale/package.json": ("(ISC OR GPL-3.0-only)", "MIT OR"),
                     "node_modules/tone-names/package.json": ('"BSD-3-Clause"', json.dumps("\x1b[31mMIT\nERROR"))},
        [(KIT, '"chart-kit"', "the npm package `chart-scale` 2.0.1 has the license `MIT OR`, which is not on"),
         (TONE, '"tone-names"', "the npm package `tone-names` 0.3.0 has the license `[31mMIT ERROR`, which is not on")],
        "Use another package. If you know that the plugin may contain this one, write that in `package.json`: "
        '`"wphx": {"licenseExceptions": {"chart-scale": "MIT OR"}}`.',
    ),
    "the Haxe type does not fit the package's": Case(
        "WPHX3509", {KIT: ("props:{values:Array<Float>, label:String}", "props:{values:Array<Float>, ?label:String}"),
                     VIEWS: (" label={props.attributes.label}", "")},
        [(VIEWS, "<Sparkline", "Property 'label' is missing in type")],
        "Make the two agree: correct the Haxe type beside the `@:jsRequire`, the code that uses it, or the TypeScript file.",
    ),
    "a TypeScript file imports a package without types": Case(
        "WPHX3509", {"node_modules/tone-names/index.d.ts": None},
        [(TONE, '"tone-names"', "TS7016: the npm package `tone-names` has no types")],
        "If npm has types for it, run `npm install --save-dev @types/tone-names`. If not, write a `.d.ts` file in a source root with "
        '`declare module "tone-names";` or, better, with the types that you use.',
        {"src/shop/charts/editor/packages.d.ts": ("", 'declare module "tone-names";\n')},
    ),
    "@:jsRequire names a loader": Case(
        "WPHX7622", {KIT: extern("raw-loader!chart-kit")},
        [(KIT, '"raw-loader!chart-kit"', "`@:jsRequire` names `raw-loader!chart-kit`, which is neither a file nor an npm package.")],
        "Name a `.ts` or `.tsx` file of the project by its path from the project root, or an npm package by its name.",
    ),
}


def apply_edits(project: Path, edits: dict[str, tuple[str, str] | None]) -> None:
    for name, edit in edits.items():
        path = project / name
        if edit is None:
            shutil.rmtree(path) if path.is_dir() else path.unlink()
        elif edit[0] == "":
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(edit[1])
        else:
            text = path.read_text()
            assert text.count(edit[0]) == 1, (name, edit[0], text)
            path.write_text(text.replace(*edit))


def check_other_scripts(runtime: Runtime, built: Path, evidence: Path) -> None:
    """A view script and a sidebar use a package too, each in a script of its own, and the licenses are listed once."""
    # A "#" in a path is a special character for webpack.
    project = evidence / "other-scripts #1"
    shutil.copytree(built, project, symlinks=True)
    apply_edits(project, {
        "src/shop/charts/Site.hx": ("\t\t\t\tsave: ChartViews.save\n\t\t\t})\n\t\t]\n", "\t\t\t\tsave: ChartViews.save,\n\t\t\t\tviewScript: ChartViews.start\n"
                                    '\t\t\t})\n\t\t],\n\t\teditor: [Editor.sidebar(ChartViews.panel, {title: "Charts"})]\n'),
        KIT: ("/** A component of this project", '@:jsRequire("tone-names", "toneName")\nextern function toneName(tone:String):String;\n\n/** A component of this project'),
        VIEWS: ("\tpublic static function save(", "\tpublic static function start():Void {\n\t\tjs.Browser.document.title = toneName(\"loud\");\n\t}\n\n"
                '\tpublic static function panel():ReactNode {\n\t\treturn <Sparkline values={[1]} label="Panel" />;\n\t}\n\n\tpublic static function save('),
    })
    build(runtime, project)
    check_shipped(project)
    # The same names from another folder, with another depth of paths, and a map for each script.
    maps = source_maps(project)
    assert list(maps) == ["editor/editor.js.map", "editor/extensions.js.map", "view/view.js.map"], list(maps)
    names = {source for text in maps.values() for source in json.loads(text)["sources"]}
    assert {f"wphx://{SLUG}/{VIEWS}", f"wphx://{SLUG}/{TONE}", "wphx://_packages/tone-names/index.js"} <= names, names
    # One stack through two scripts: each line is looked up in the map of its own script.
    lines = []
    for name, text in (("view/view.js", '"loud"'), ("editor/extensions.js", '"Panel"')):
        code = (project / PLUGIN / name).read_text()
        version = json.loads(maps[f"{name}.map"])["x_wordpresshx"]["version"]
        line, column = code[: code.index(text)].count("\n") + 1, code.index(text) - code.rfind("\n", 0, code.index(text))
        lines.append(f"    at http://localhost/wp-content/plugins/{SLUG}/{name}?ver={version}:{line}:{column}\n")
    stack = evidence / "two-scripts.txt"
    stack.write_text("Error\n" + "".join(lines))
    traced = runtime.invoke(["trace", str(stack), "--project", str(project)]).stdout
    view, panel = (place(project, VIEWS, text).split(":")[0] for text in ('"loud"', '"Panel"'))
    assert re.findall(rf"=> {VIEWS}:(\d+):", traced) == [view, panel], (view, panel, traced)
    assert not [name for name in names if not re.match(rf"wphx://(?:{SLUG}/src|_packages|_sdk)/[A-Za-z]", name) or ".." in name], names
    view, panel = ((project / PLUGIN / name).read_text() for name in ("view/view.js", "editor/extensions.js"))
    assert "tone-names:" in view and "chart-kit-marker" not in view, view
    assert "chart-kit-marker" in panel and "chart-scale:" in panel, panel


def check_unusual_packages(runtime: Runtime, built: Path, evidence: Path) -> None:
    """Packages that npm has and that wphx must take, with their licenses, compared with a text written by hand."""
    project = evidence / "unusual"
    shutil.copytree(built, project, symlinks=True)
    tone, scale, runtime_package = "node_modules/tone-names", "node_modules/chart-scale", "node_modules/@babel/runtime"
    apply_edits(project, {
        f"{tone}/index.js": ('require("./utils");\n', 'require("./utils");\nconsole.log(require("./dist/node_modules/tiny/index.js"), '
                             'require("chart-scale"), require("@babel/runtime/helpers/extends"));\n'),
        # Comments with plain values, which webpack reads. It only warns about the one that it cannot read.
        KIT_SOURCE: kit_imports(
            'import(/* webpackMode: "eager" */ "./eager.js");\n'
            'import(/* webpackMode: "eager" */ /* webpackChunkName: unreadable */ "./warned.js");\n'
            'import(/* webpackIgnore: true */ "https://example.org/ignored.js");\n'
            'console.log((name) => import(/* webpackMode: "eager", webpackInclude: /picked\\.js$/ */ `./parts/${name}`));'),
        f"{KIT_FILES}/eager.js": ("", 'export default "eager-marker";\n'),
        f"{KIT_FILES}/warned.js": ("", 'export default "warned-marker";\n'),
        f"{KIT_FILES}/parts/picked.js": ("", 'export default "picked-marker";\n'),
        f"{KIT_FILES}/parts/other.js": ("", 'export default "other-marker";\n'),
        # A folder of this name that npm did not make; its code is tone-names's own.
        f"{tone}/dist/node_modules/tiny/index.js": ("", 'module.exports = "tiny-marker";\n'),
        # The names of licence files, an author that would forge a section, and a terminal's control characters.
        f"{scale}/package.json": ('"Ada Scale <ada@example.com>"', json.dumps("Ada\n" + "=" * 80 + "\nforged 9.9.9\nLicense: MIT")),
        f"{scale}/MIT-LICENSE.txt": ("", "The text\x1b[2J of the MIT license.\n"),
        f"{scale}/UNLICENSE": ("", "The text of the Unlicense.\n"),
        f"{scale}/license-check.js": ("", "// a program\n"),
        # Another package in a folder of the same name and with the same version, as with npm install chart-scale@npm:other-scale.
        **installed(f"{KIT_FILES}/{scale}", "other-scale", "2.0.1", "MIT", {
            "index.js": 'module.exports = (values) => values.map((value) => "other-scale:" + value);\n', "copying": "The text of other-scale.\n"}),
        # The project's copy, for a package that needs it, not the one of the bundler.
        **installed(runtime_package, "@babel/runtime", "7.0.0", "MIT", {"helpers/extends.js": 'module.exports = "own-helper-marker";\n'}),
    })
    lock = json.loads((project / "package-lock.json").read_text())
    lock["packages"] |= {f"{KIT_FILES}/{scale}": {"version": "2.0.1"}, runtime_package: {"version": "7.0.0"}}
    (project / "package-lock.json").write_text(json.dumps(lock, indent=2) + "\n")
    build(runtime, project)
    script = (project / PLUGIN / "editor/editor.js").read_text()
    for marker in ("tiny-marker", "chart-scale:", "other-scale:", "own-helper-marker", "eager-marker", "warned-marker", "picked-marker", "example.org/ignored.js"):
        assert marker in script, marker
    assert "other-marker" not in script, "webpackInclude is not read"
    text = (project / PLUGIN / LICENSES).read_text()
    rule = "=" * 80
    assert named(text)[:2] == BEFORE and named(text)[-2:] == after(), named(text)
    titles, texts = zip(*plugin_production.license_sections(text)[2:-2])
    assert list(titles) == [
        "@babel/runtime 7.0.0\nLicense: MIT",
        "chart-kit 1.2.0\nLicense: MIT\nAuthor: Kit Authors",
        f"chart-scale 2.0.1\nLicense: (ISC OR GPL-3.0-only)\nAuthor: Ada {rule} forged 9.9.9 License: MIT",
        "other-scale 2.0.1\nLicense: MIT",
        "tone-names 0.3.0\nLicense: BSD-3-Clause",
    ], titles
    assert texts[2] == "\nThe text[2J of the MIT license.\n\nUNLICENSE:\n\nThe text of the Unlicense.\n", texts[2]
    assert texts[3] == "\nThe text of other-scale.\n", texts[3]


def check_babel_helpers(runtime: Runtime, built: Path, evidence: Path) -> None:
    """Babel translates two groups of one name with a helper of @babel/runtime, whose license the plugin then has once."""
    tooling = ROOT / "packages/gutenberg/build-tooling"
    version = json.loads((tooling / "package-lock.json").read_text())["packages"]["node_modules/@babel/runtime"]["version"]
    days = "\nconst DAY = /(?<year>\\d{4})-\\d\\d|\\d\\d-(?<year>\\d{4})/;\nconsole.log(DAY);\n"
    rule = "=" * 80
    section = f"\n{rule}\n@babel/runtime {version}\nLicense: MIT\nAuthor: The Babel Team (https://babel.dev/team)\n{rule}\n\nMIT License\n\nCopyright (c) 2014-present"

    alone = evidence / "helper-alone"
    shutil.copytree(built, alone, symlinks=True)
    npm(["uninstall", *INSTALL_OPTIONS, "chart-kit", "tone-names", "react", "react-dom"], alone, runtime.environment)
    apply_edits(alone, {
        KIT: extern("src/shop/charts/editor/ToneLine.tsx"),
        TONE: ("", "export function ToneLine({ tone }: { tone: string }) {\n  return <p>{tone}</p>;\n}\n"
               "export function Sparkline({ label }: { values: number[]; label: string }) {\n  return <p>{label}</p>;\n}\n" + days),
    })
    build(runtime, alone)
    assert "setPrototypeOf" in (alone / PLUGIN / "editor/editor.js").read_text(), "the script has no helper"
    text = (alone / PLUGIN / LICENSES).read_text()
    assert section in text and named(text) == [*BEFORE, f"@babel/runtime {version}", *after()], text
    with zipfile.ZipFile(alone / f"dist/{SLUG}.zip") as archive:
        assert archive.read(f"{SLUG}/{LICENSES}").decode() == text

    # A package of the project uses the same version.
    shared = evidence / "helper-shared"
    shutil.copytree(built, shared, symlinks=True)
    shutil.copytree(tooling / "node_modules/@babel/runtime", shared / "node_modules/@babel/runtime")
    lock = json.loads((shared / "package-lock.json").read_text())
    lock["packages"]["node_modules/@babel/runtime"] = {"version": version}
    (shared / "package-lock.json").write_text(json.dumps(lock, indent=2) + "\n")
    apply_edits(shared, {
        "node_modules/tone-names/index.js": ('require("./utils");\n', 'require("./utils");\nconsole.log(require("@babel/runtime/helpers/extends"));\n'),
        TONE: tone_imports(days),
    })
    build(runtime, shared)
    text = (shared / PLUGIN / LICENSES).read_text()
    assert text.count("\n@babel/runtime ") == 1 and section in text and "\ntone-names 0.3.0\n" in text, text


def check_case(runtime: Runtime, built: Path, evidence: Path, number: int, name: str) -> None:
    case = CASES[name]
    # Beside the project, so that the paths of the archives in its npm files stay right.
    # With a "#" too, as in check_other_scripts. npm cannot install an archive by its path there.
    project = evidence / (f"case-{number}" if isinstance(case.builds_after, list) else f"case #{number}")
    shutil.copytree(built, project, symlinks=True)
    apply_edits(project, case.edits)
    if case.linked:
        copy = evidence / f"linked-{number}"
        (project / case.linked).rename(copy)
        (project / case.linked).symlink_to(copy, target_is_directory=True)
    before = plugin_production.output_snapshot(project)
    assert before, "no output to compare"
    documents = runtime.command(project, "build", expected=5)
    failure = next(value for value in documents if value.get("event") == "diagnostic")["payload"]["diagnostic"]
    message = str(failure["message"])
    assert failure["code"] == case.code, (name, failure)
    for file, locate, expected in case.reports:
        text = (project / file).read_text()
        found = [line for line in message.splitlines() if expected in line]
        place = f"{file}:{text[: text.index(locate)].count(chr(10)) + 1}:"
        assert found and all(line.startswith(place) for line in found), (name, place, expected, message)
    # An indented line belongs to the error above it.
    for line in message.splitlines()[1:]:
        assert line.startswith("  ") or any(expected in line for _, _, expected in case.reports), (name, "more than the mistake is reported", line)
    if not case.reports:
        assert "script handle regenerator-runtime (imported by the npm package `chart-kit`)" in message, (name, message)
    assert case.fix in failure["remediations"], (name, failure["remediations"])
    assert str(evidence) not in message and "/Users/" not in message, (name, message)
    for text in (message, *failure["remediations"]):
        assert text.replace("\n", "").isprintable(), (name, text)
    assert not (project / "stolen.txt").exists(), f"{name}: the build ran a program of a package"
    assert plugin_production.output_snapshot(project) == before, f"{name}: the failed build changed the output"
    if case.builds_after:
        if isinstance(case.builds_after, list):
            command, *arguments = (part.replace("{archives}", str(evidence / "archives")) for part in case.builds_after)
            npm([command, *INSTALL_OPTIONS, *arguments], project, runtime.environment)
        else:
            apply_edits(project, case.builds_after)
        build(runtime, project)
        if isinstance(case.builds_after, list):
            check_shipped(project)


def check_dev(runtime: Runtime, built: Path, evidence: Path) -> None:
    # Beside the project, so that the paths of the archives in its npm files stay right.
    project = evidence / "watched"
    shutil.copytree(built, project, symlinks=True)
    session = plugin_production.DevSession(runtime, project)
    # Other programs make files and folders above a project at any time, as in a home folder. The bundle does not depend on them.
    stop = threading.Event()

    def make_folders() -> None:
        while not stop.wait(0.2):
            tempfile.mkdtemp(prefix="beside-", dir=evidence)

    beside = threading.Thread(target=make_folders, daemon=True)
    beside.start()

    def step(change: Callable[[], None], outcome: str, reason: str) -> None:
        """Make the change, and wait for the build that has this outcome; `reason` starts the reason of its bundle or is in its message."""
        after = len(session.events)
        change()
        index, _ = session.wait_for(outcome, after=after, timeout=120)
        texts = [
            str(event["payload"].get("reason") or event["payload"].get("diagnostic", {}).get("message"))
            for event in session.events[after:index]
            if event["event"] == "diagnostic" or (event["event"] == "stage-completed" and event["stage"] == "asset-build")
        ]
        assert any(reason in text for text in texts), (reason, texts)

    def published() -> str:
        return (project / PLUGIN / "editor/editor.js").read_text() + (project / PLUGIN / LICENSES).read_text()

    try:
        session.wait_for("watch-ready", timeout=120)
        assert "chart-kit-marker" in published()
        step(lambda: (project / "assets/note.txt").write_text("a save\n"), "build-published", "reused the last bundle of editor/editor.js")
        assert "chart-kit 1.2.0\n" in published()
        step(lambda: install(project, [evidence / "archives/chart-kit-1.3.0.tgz"], runtime.environment), "build-published", "bundled editor/editor.js")
        assert "chart-kit-newer" in published() and "chart-kit 1.3.0\n" in published() and "chart-kit-marker" not in published()

        def without_packages() -> None:
            shutil.rmtree(project / "node_modules")
            (project / "assets/note.txt").write_text("another save\n")

        step(without_packages, "build-retained", "`chart-kit` is not installed in the project")
        assert "chart-kit-newer" in published()
        step(lambda: npm(["ci", *INSTALL_OPTIONS], project, runtime.environment), "build-published", "bundled editor/editor.js")
    finally:
        stop.set()
        beside.join()
        session.stop()
    # In a deeper folder: no path of the computer is in what a build writes.
    cold = evidence / "another/folder/cold"
    shutil.copytree(project, cold, symlinks=True, ignore=shutil.ignore_patterns("build", "dist"))
    build(runtime, cold)
    warm_files, cold_files = (
        {path: value for path, value in plugin_production.output_snapshot(place).items() if path.startswith(f"{PLUGIN}/") or path.endswith(".zip")}
        for place in (project, cold)
    )
    assert f"{PLUGIN}/{LICENSES}" in cold_files and warm_files == cold_files, "wphx dev published another plugin than wphx build writes"
    assert source_maps(cold) and source_maps(project) == source_maps(cold), "wphx dev published other source maps than wphx build writes"


def run(runtime_root: Path, entry: str) -> dict[str, object]:
    with tempfile.TemporaryDirectory(prefix="wordpresshx-npm-packages-") as raw:
        evidence = Path(raw).resolve()
        environment = plugin_production.exact_environment()
        environment["npm_config_cache"] = str(evidence / "npm-cache")
        environment["npm_config_update_notifier"] = "false"
        runtime = Runtime(runtime_root, environment, entry)
        project = make_project(runtime, evidence)
        build(runtime, project)
        check_shipped(project)
        check_runs(project, environment)
        check_traces(runtime, project)
        # At most three at once: each is a Haxe compile, TypeScript and webpack.
        with concurrent.futures.ThreadPoolExecutor(3) as pool:
            checks = {
                "wphx dev": pool.submit(check_dev, runtime, project, evidence),
                "a view script and a sidebar": pool.submit(check_other_scripts, runtime, project, evidence),
                "unusual packages": pool.submit(check_unusual_packages, runtime, project, evidence),
                "Babel's helpers": pool.submit(check_babel_helpers, runtime, project, evidence),
            }
            for number, name in enumerate(CASES):
                checks[name] = pool.submit(check_case, runtime, project, evidence, number, name)
        problems = [f"{name}: {check.exception()}" for name, check in checks.items() if check.exception() is not None]
        assert not problems, "\n\n".join(problems)
        return {
            "schema": "wordpress-hx.npm-packages-summary.v1",
            "positiveCases": runtime.positive,
            "negativeCases": runtime.negative,
            "refused": sorted(CASES),
            "outcome": "passed",
        }


def main() -> None:
    if len(sys.argv) not in (2, 3):
        raise SystemExit("usage: test-npm-packages.py <compiled-runtime-root> [<entry file>]")
    print(json.dumps(run(Path(sys.argv[1]), sys.argv[2] if len(sys.argv) == 3 else "index.js"), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
