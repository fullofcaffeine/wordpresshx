#!/usr/bin/env python3
"""Check when `wphx dev` uses its last editor bundle again, and that the plugin is then what a cold `wphx build` writes.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-bundle-reuse.py [--part 1|2] [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node. The steps
below are in two parts, each with a wphx dev session, project and bundler of
its own: part 1 has steps 1 to 14, part 2 the others. Without --part both run,
one after the other. In CI each part has a lane of the haxe job, dev-bundle-1
and dev-bundle-2: one session for all steps took up to nine minutes.

`wphx dev` does not run webpack again when everything the last bundle was
made of has the same content (LastEditorBundles.hx). The test runs `wphx dev
--services=none` on a copy of examples/first-vertical and changes one input at
a time. For each step the test says by hand whether webpack must run, and
reads what wphx dev did from the reason of the asset-build stage, and where
the input changes the script it requires another script. Steps 1, 3, 4, 7, 8,
9, 9b, 12, 14, 22 and 32 also build the same source with a cold `wphx build`, which
knows no last bundle, and require the same plugin folder and ZIP (`diff -r`,
`cmp`; test-warm-editor.py lists what the comparison leaves out). Each cold
build takes 13 seconds in CI, so the steps between them have none: what they
changed is still there in the next comparison.

wphx runs from a private copy of its runtime whose browser SDK has a bundler
folder of its own (hard links to the installed packages), so that the test can
change the bundler's configuration, lock file and packages.

The steps, in order; "bundles" means that webpack must run:

1. a constant in server code: reuses. 2. a text in a block view: bundles.
3. the text back as it was before: bundles (only the last bundle is kept).
4. a default in an attributes class, which PHP and the view share: bundles.
5. an asset added: reuses. 6. a stylesheet for a block, which only its
   block.json names, and 7. another content of that stylesheet: both reuse,
   and publish the block.json and the stylesheet.
8. a type error in a view, after a reused bundle: fails with the message and
   the position of the cold build. 9. its fix: reuses, as the last bundle was
   made of the same source.
   9a. a React component in a .tsx file of the project: bundles. 9b. another
   text in that file alone: bundles. 9c. an asset: reuses. 9d. the component
   removed: bundles.
10. a view that uses a function of a JavaScript file outside the generated
    code (`@:jsRequire` with a path): bundles. 11. another content of that
    file, with no change of the project's Haxe: bundles. 12. a syntax error in
    it: webpack fails, and wphx dev keeps its plugin, as the cold build fails.
    13. its fix: bundles, as the file was written again. 14. a new file that webpack
    takes instead of it: bundles.

Part 2 starts with the view and the two JavaScript files as step 14 left them.

15. to 17. another byte in the bundler's package-lock.json, in npm's record of
the installed packages, and in package.json: each bundles, and the bytes
stay the same.
18. another setting in webpack.config.cjs, 19. another line in a package that
    the bundler loads, 20. in Terser, which runs in worker processes, and
    21. in .browserslistrc of @wordpress/scripts, which is data and no module:
    each bundles, and the script changes. 22. an asset again: reuses.
23. the file of step 14 removed while the bundler runs, after it read it: the
    bundle of that build holds the old text.
    24. an asset: bundles, with the file of step 13.
25. that file changed, and its folder exchanged for another one while the
    bundler runs, whose files have old times: as step 23. 26. an asset: bundles.
27. the file dated tomorrow: bundles. 28. an asset: bundles too, as a file with
    a time after the bundler's start may have changed while the bundler ran.
29. the file through a loader that also reads a note without telling webpack:
    bundles. 30. another note: bundles, as no bundle with such a loader is kept.
31. a sidebar, so a second script: bundles both. 32. a text in the sidebar:
    bundles editor/extensions.js and reuses editor/editor.js.
33. a CommonJS file that the outside file imports requires a folder, where
    webpack first looks for a file of that name: bundles. 34. an asset: reuses.
35. that file uses the names in a folder above the bundler: bundles.
    36. another name there: bundles, as no bundle with such names is kept.
    A cold build cannot be compared from step 33 on: webpack makes the id of a
    CommonJS module from its path, which starts at the build's own temporary
    folder, so the bytes can differ although webpack ran.

Steps 23 and 25 change the file from a hook that the test adds to the private
webpack.config.cjs, so they do not depend on timing. Do not run two copies of
the test on one checkout: a new hard link changes the change time of the
packages that both use.

After Ctrl-C no compile server may be left (Session.stop checks it).
"""

from __future__ import annotations

import argparse
import json
import os
import shutil
import sys
import tempfile
import time
from importlib import import_module
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
warm_editor = import_module("test-warm-editor")

REPOSITORY = warm_editor.REPOSITORY
TOOLING = Path("packages/gutenberg/build-tooling")
PARTS = (1, 2)
SCRIPT = Path("build/wordpress") / warm_editor.DEV_SLUG / "editor/editor.js"

CARD_STYLE = """			Blocks.dynamicBlock(LatestRecipes, {
				style: "assets/latest.css","""


# A React component of the project, and the extern that gives it to the view.
BADGE = """export function Badge({ text }: { text: string }) {
  return <em>{text}: badge 1</em>;
}
"""
BADGE_EXTERN = """
@:jsRequire("src/recipe/cards/editor/Badge.tsx", "Badge")
extern function Badge(props:{text:String}):BrowserNode;
"""


# For the private webpack.config.cjs: run the code of the file DURING once, after webpack has read every file.
DURING_HOOK = """
module.exports.plugins.push({
  apply(compiler) {
    compiler.hooks.afterCompile.tap("During", () => {
      const fs = require("node:fs");
      if (fs.existsSync(DURING)) {
        const code = fs.readFileSync(DURING, "utf8");
        fs.unlinkSync(DURING);
        new Function("fs", code)(fs);
      }
    });
  },
});
"""

# A webpack loader whose result holds a file that it does not report.
NOTE_LOADER = """module.exports = (source) =>
  source.replace(/outside \\d/, require("node:fs").readFileSync(__dirname + "/note.txt", "utf8"));
"""


def link_or_copy(source: str, destination: str) -> None:
    try:
        os.link(source, destination)
    except OSError:
        shutil.copy2(source, destination)


def link_children(source: Path, destination: Path, leave_out: str) -> None:
    destination.mkdir()
    for child in source.iterdir():
        if child.name != leave_out:
            (destination / child.name).symlink_to(child)


def private_runtime(entry: Path, scratch: Path) -> tuple[Path, Path]:
    """A copy of the wphx runtime whose browser SDK is this checkout with a bundler folder of its own; the entry and that folder."""
    runtime = scratch / "runtime"
    shutil.copytree(entry.parent, runtime, symlinks=True, ignore=shutil.ignore_patterns("browser-sdk"))
    sdk = runtime / "browser-sdk"
    link_children(REPOSITORY, sdk, "packages")
    link_children(REPOSITORY / "packages", sdk / "packages", "gutenberg")
    link_children(REPOSITORY / "packages/gutenberg", sdk / "packages/gutenberg", "build-tooling")
    shutil.copytree(REPOSITORY / TOOLING, sdk / TOOLING, symlinks=True, copy_function=link_or_copy)
    return runtime / entry.name, sdk / TOOLING


def rewrite(path: Path, text: str) -> None:
    """Replace the file rather than write into it: it can be a hard link to an installed package."""
    temporary = path.with_name(path.name + ".new")
    temporary.write_text(text, encoding="utf-8")
    temporary.replace(path)


def edit(path: Path, old: str, new: str) -> None:
    text = path.read_text(encoding="utf-8")
    if text.count(old) != 1:
        raise SystemExit(f"edit anchor {old!r} is not in {path} exactly once")
    rewrite(path, text.replace(old, new))


class BundleChecks(warm_editor.DevChecks):
    def save(self, session, name: str, change, bundles: bool, fails: str | None = None, same_message: bool = True, script_changes: bool | None = None,
             cold: bool = False, reason: str | None = None) -> None:
        """One step. `bundles`: webpack must run. `fails`: the code of the failure that wphx dev and the cold build must
        report, with the same message and position unless `same_message` is false (webpack's holds a time). `script_changes`:
        whether the published script must change, where the step's point depends on it. `cold`: compare with a cold build.
        `reason`: the start of the asset-build reason, when a plugin has more than one script."""
        script = (self.dev / SCRIPT).read_bytes()
        before = len(session.events)
        change()
        outcome = session.settle(before)
        events = session.events[before : outcome + 1]
        cold_build = self.cold_build() if cold else None
        problems: list[str] = []
        if fails is None:
            if session.events[outcome].get("event") != "build-published":
                problems.append(f"wphx dev did not publish: {self.failed_messages(events)}")
            elif cold_build is not None and cold_build.returncode != 0:
                problems.append(f"the cold build exited {cold_build.returncode}: {(cold_build.stdout + cold_build.stderr)[-2000:]}")
            elif cold_build is not None:
                problems += self.compare(session.events[outcome]["payload"].get("reason") == "unchanged")
            reasons = [str(event["payload"].get("reason")) for event in events if event.get("event") == "stage-completed" and event.get("stage") == "asset-build"]
            expected = reason or "@wordpress/scripts bundled editor/editor.js" if bundles else "reused the last bundle of editor/editor.js"
            if len(reasons) != 1 or not reasons[0].startswith(expected):
                problems.append(f"expected the asset-build reason {expected!r}, got {reasons}")
        else:
            assert cold_build is not None
            cold_events = [json.loads(line) for line in cold_build.stdout.splitlines() if line.startswith("{")]
            found, wanted = (
                [event["payload"]["diagnostic"] for event in listed if event.get("event") == "diagnostic" and event.get("status") == "failed"]
                for listed in (events, cold_events)
            )
            if session.events[outcome].get("event") != "build-retained" or cold_build.returncode == 0:
                problems.append("a source that does not build was published")
            if [item.get("code") for item in found] != [fails] or [item.get("code") for item in wanted] != [fails]:
                problems.append(f"expected {fails}, wphx dev reported {found}, the cold build {wanted}")
            elif same_message and found != wanted:
                problems.append(f"wphx dev reported {found}, the cold build {wanted}")
        changed = (self.dev / SCRIPT).read_bytes() != script
        if script_changes is not None and changed != script_changes:
            problems.append(f"expected the script {'to change' if script_changes else 'to stay as it was'}")
        if problems:
            self.failures.append(f"{name}: " + "; ".join(problems))
            print(f"✗ {name}\n  " + "\n  ".join(problems), flush=True)
        else:
            print(f"✓ {name}", flush=True)

    def run_steps(self, part: int, tooling: Path, outside: Path) -> None:
        """The steps of one part, in one session of wphx dev. Each step stands in one branch below, so it runs in one part."""
        source = self.dev / "src/recipe/cards"
        view = source / "editor/LatestRecipesEditor.hx"
        component = source / "editor/Badge.tsx"
        assets = self.dev / "assets"
        outside.mkdir()
        helper = outside / "label.js"
        during = outside.with_name("during.js")
        saves = 0

        def with_save(change):
            """`change` to a file wphx dev does not watch, then a save it builds: a new asset, so that no Haxe file changes."""

            def apply() -> None:
                nonlocal saves
                saves += 1
                change()
                self.warm_server.write(assets / f"save-{saves}.txt", "a save\n")

            return apply

        def add_style() -> None:
            self.warm_server.write(assets / "latest.css", ".latest { color: red; }\n")
            edit(source / "Site.hx", "\t\t\tBlocks.dynamicBlock(LatestRecipes, {", CARD_STYLE)

        def use_helper() -> None:
            edit(view, "{tr('Latest recipes: ${attributes.count}')}", "{Outside.label()}: {attributes.count}")
            path = json.dumps(str(outside / "label"))
            with view.open("a", encoding="utf-8") as file:
                file.write(f'\n@:jsRequire({path})\nextern class Outside {{\n\tstatic function label():String;\n}}\n')

        def use_component() -> None:
            component.write_text(BADGE, encoding="utf-8")
            edit(view, "<Button onClick", '<Badge text="Recipes" /><Button onClick')
            rewrite(view, view.read_text(encoding="utf-8") + BADGE_EXTERN)

        def remove_component() -> None:
            edit(view, '<Badge text="Recipes" />', "")
            edit(view, BADGE_EXTERN, "")
            component.unlink()

        def append(relative: str, text: str):
            return with_save(lambda: rewrite(tooling / relative, (tooling / relative).read_text(encoding="utf-8") + text))

        # The example's panel is a second script: without it, the sidebar of step 31 adds the first one.
        edit(source / "Site.hx", warm_editor.PANEL_ENTRY, "\n")
        if part == 1:
            helper.write_text('export const label = () => "outside 1";\n', encoding="utf-8")
        else:
            helper.write_text('export const label = () => "outside 2";\n', encoding="utf-8")
            (outside / "label.jsx").write_text('export const label = () => "outside 3";\n', encoding="utf-8")
            use_helper()
        session = self.warm_server.Session(self.wphx, self.dev, self.environment)
        try:
            session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            if part == 1:
                self.save(session, "a constant in server code", lambda: edit(source / "Kitchen.hx", "FOOTER_LENGTH = 60;", "FOOTER_LENGTH = 61;"), False, cold=True)
                self.save(session, "a text in a block view", lambda: edit(view, "Show one more", "Show another"), True, script_changes=True)
                self.save(session, "the text back as it was", lambda: edit(view, "Show another", "Show one more"), True, script_changes=True, cold=True)
                self.save(session, "a default in a class that PHP and the view share",
                          lambda: edit(source / "LatestRecipes.hx", "count = 3;", "count = 4;"), True, cold=True)
                self.save(session, "an asset added", with_save(lambda: None), False)
                self.save(session, "a stylesheet for a block", add_style, False)
                self.save(session, "another content of the stylesheet",
                          lambda: self.warm_server.write(assets / "latest.css", ".latest { color: blue; }\n"), False, cold=True)
                self.save(session, "a type error in a view, after a reused bundle",
                          lambda: edit(view, "{count: attributes.count + 1}", "{count: attributes.counted + 1}"), False, fails="WPHX2002", cold=True)
                self.save(session, "its fix", lambda: edit(view, "{count: attributes.counted + 1}", "{count: attributes.count + 1}"), False, cold=True)
                self.save(session, "a view that uses a React component in a .tsx file", use_component, True, script_changes=True)
                self.save(session, "another text in that file", lambda: edit(component, "badge 1", "badge 2"), True, script_changes=True, cold=True)
                self.save(session, "an asset, with that component", with_save(lambda: None), False)
                self.save(session, "the component removed", remove_component, True, script_changes=True)
                self.save(session, "a view that uses a JavaScript file outside the generated code", use_helper, True, script_changes=True)
                self.save(session, "another content of that file", with_save(lambda: edit(helper, "outside 1", "outside 2")), True, script_changes=True)
                self.save(session, "a syntax error in that file", with_save(lambda: edit(helper, "() =>", "() =")), True,
                          fails="WPHX3503", same_message=False, cold=True)
                self.save(session, "its fix", with_save(lambda: edit(helper, "() =", "() =>")), True)
                self.save(session, "a new file that webpack takes instead of it",
                          with_save(lambda: (outside / "label.jsx").write_text(helper.read_text(encoding="utf-8").replace("outside 2", "outside 3"), encoding="utf-8")),
                          True, script_changes=True, cold=True)
            else:
                for relative in ("package-lock.json", "node_modules/.package-lock.json", "package.json"):
                    self.save(session, f"another byte in the bundler's {relative}", append(relative, "\n"), True, script_changes=False)
                self.save(session, "another setting in webpack.config.cjs",
                          append("webpack.config.cjs", "\nmodule.exports.output = { ...module.exports.output, iife: false };\n"), True, script_changes=True)
                dependency = tooling / "node_modules/@wordpress/scripts/config/webpack.config.js"
                self.save(session, "another line in a package that the bundler loads",
                          with_save(lambda: edit(dependency, "passes: 2,", "passes: 2, sequences: false,")), True, script_changes=True)
                self.save(session, "another line in Terser", append(
                    "node_modules/terser/dist/bundle.min.js",
                    "\n;{ const minify = exports.minify; exports.minify = async (...given) => {"
                    " const result = await minify(...given); result.code += '/* changed */'; return result; }; }\n",
                ), True, script_changes=True)
                self.save(session, "the browsers in @wordpress/scripts' .browserslistrc", with_save(
                    lambda: rewrite(tooling / "node_modules/@wordpress/scripts/config/.browserslistrc", "ie 11\n")), True, script_changes=True)
                self.save(session, "an asset again", with_save(lambda: None), False, cold=True)

                configuration = tooling / "webpack.config.cjs"
                rewrite(configuration, configuration.read_text(encoding="utf-8") + DURING_HOOK.replace("DURING", json.dumps(str(during))))
                self.save(session, "a file removed while the bundler runs",
                          with_save(lambda: during.write_text(f"fs.unlinkSync({json.dumps(str(outside / 'label.jsx'))});", encoding="utf-8")), True)
                self.save(session, "an asset, after the file was removed", with_save(lambda: None), True, script_changes=True)
                other = outside.with_name("other")
                other.mkdir()
                (other / "label.js").write_text('export const label = () => "outside 4";\n', encoding="utf-8")

                def exchange_folders() -> None:
                    edit(helper, "outside 2", "outside 5")  # so that the bundler runs
                    moves = [(outside, outside.with_name("gone")), (other, outside)]
                    during.write_text("".join(f"fs.renameSync({json.dumps(str(old))}, {json.dumps(str(new))});" for old, new in moves), encoding="utf-8")

                self.save(session, "a folder exchanged while the bundler runs", with_save(exchange_folders), True)
                self.save(session, "an asset, after the folder was exchanged", with_save(lambda: None), True, script_changes=True)

                later = time.time() + 86400
                self.save(session, "a file that webpack reads, dated tomorrow", with_save(lambda: os.utime(helper, (later, later))), True)
                self.save(session, "an asset, while that file has its date", with_save(lambda: None), True)
                os.utime(helper)

                loader, note = outside / "loader.js", outside / "note.txt"
                loader.write_text(NOTE_LOADER, encoding="utf-8")
                note.write_text("note 1", encoding="utf-8")
                time.sleep(2)  # so that the time of these files is no reason to bundle again
                path = json.dumps(str(outside / "label"))
                through = json.dumps(f"!!{loader}!{helper}")
                self.save(session, "a file through another loader", lambda: edit(view, f"@:jsRequire({path})", f"@:jsRequire({through})"), True, script_changes=True)
                self.save(session, "another note, which that loader reads without telling webpack",
                          with_save(lambda: note.write_text("note 2", encoding="utf-8")), True, script_changes=True)

                def add_sidebar() -> None:
                    self.warm_server.write(source / "editor/Pantry.hx", warm_editor.PANTRY)
                    edit(view, f"@:jsRequire({through})", f"@:jsRequire({path})")
                    edit(source / "Site.hx", "\t\tblocks: [", warm_editor.SIDEBAR_ENTRY)

                self.save(session, "a sidebar, so a second script", add_sidebar, True,
                          reason="@wordpress/scripts bundled editor/editor.js and editor/extensions.js")
                self.save(session, "a text in the sidebar", lambda: edit(source / "editor/Pantry.hx", "Flour and salt", "Flour and yeast"), True,
                          reason="@wordpress/scripts bundled editor/extensions.js with their asset files; reused the last bundle of editor/editor.js", cold=True)

                # webpack takes the outside .js file for a strict module, where `require` means nothing; a .cjs file is CommonJS.
                common = outside / "common.cjs"
                (outside / "folder").mkdir()
                (outside / "folder/index.js").write_text('export const name = "name 1";\n', encoding="utf-8")
                common.write_text('exports.names = () => require("./folder").name;\n', encoding="utf-8")
                self.save(session, "an import of a folder", with_save(lambda: rewrite(
                    helper, 'import { names } from "./common.cjs";\nexport const label = () => names();\n')), True, script_changes=True)
                self.save(session, "an asset, with that import", with_save(lambda: None), False)

                above = tooling
                while above not in outside.parents:
                    above = above.parent
                (above / "extra-1.js").write_text("", encoding="utf-8")
                context = f"require.context({json.dumps(str(above))}, false, /extra-\\d\\.js$/)"
                self.save(session, "the names in a folder above the bundler", with_save(
                    lambda: rewrite(common, f"exports.names = () => {context}.keys().join();\n")), True, script_changes=True)
                self.save(session, "another name there", with_save(
                    lambda: (above / "extra-2.js").write_text("", encoding="utf-8")), True, script_changes=True)
        finally:
            print(f"  wphx dev exited with {session.stop()}", flush=True)


def main() -> None:
    parser = argparse.ArgumentParser(description="Check when wphx dev uses its last editor bundle again.")
    parser.add_argument("--part", type=int, choices=PARTS, help="run only this part of the steps")
    parser.add_argument("wphx", nargs="?", type=Path, default=warm_editor.PACKAGE / "build/wphx.js")
    arguments = parser.parse_args()
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []
    for part in PARTS if arguments.part is None else (arguments.part,):
        print(f"part {part}", flush=True)
        with tempfile.TemporaryDirectory(prefix="wordpresshx-bundle-reuse-", dir=temporary_parent) as raw:
            scratch = Path(raw).resolve()
            entry, tooling = private_runtime(arguments.wphx.resolve(), scratch)
            checks = BundleChecks(["node", str(entry)], scratch)
            checks.run_steps(part, tooling, scratch / "outside")
        failures += checks.failures
    if failures:
        raise SystemExit("bundle reuse checks failed:\n" + "\n".join(failures))
    print("bundle reuse checks passed")


if __name__ == "__main__":
    main()
