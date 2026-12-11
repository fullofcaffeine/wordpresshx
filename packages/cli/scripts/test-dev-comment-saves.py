#!/usr/bin/env python3
"""Check that `wphx dev` compiles nothing for a save that changes only line comments, and builds every other save.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-comment-saves.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
test-dev-unchanged-publish.py runs these checks after its own, so CI runs
them in the dev-warm lane of the haxe job and in the node-range job.

Haxe's lexer drops the text of a `//` comment before parsing, so a save that
changes only that text, and no line break, gives every compile the same
tokens at the same lines and columns. `wphx dev` then compiles nothing: it
still checks its tools and the published files, and reports
`build-published` with the reason `unchanged` and the detail `comments-only`
(CommentBlindInputs, HaxeLineComments). Every other save is built as before.
The rule is conservative: block and doc comments, `.hxx` files, a project
with a macro, a file with `#if` or with a `<` that could be a comparison or
open inline markup, and a save after a failed build are always built. Plugins
with blocks and server markup (an editor and a markup compile) get the same
rule; test-warm-editor.py --dev checks it on Recipe Cards.

The test makes the plugin of test-warm-server.py (a hook callback, a REST
route and a settings page) and adds comments to it, then runs `wphx dev
--services=none --json` and edits it step by step. After each step it builds
the same source with a cold `wphx build` in a new copy of the project and
compares the output roots and ZIPs as test-warm-server.py does, so a save
that wphx dev did not compile must leave exactly what a compile publishes.
Each step says by hand what wphx dev must do:

- comments-only: no compile (no typing stage, no compile-server request),
  `build-published` with the reason `unchanged` and the detail
  `comments-only`, no reload, and no file written;
- unchanged: a compile, then `build-published` with the reason `unchanged`
  and no detail;
- published: a compile that publishes;
- fails: a compile that fails, and the cold build fails too.

The steps:

1. a line comment rewritten (comments-only); 2. made longer, with letters
   outside ASCII (comments-only); 3. in one save, comments in the entry
   point, after code on its line, in a test, and at the end of a file
   without a line break (comments-only);
4. a block comment (unchanged); 5. the callback class's doc comment, which
   the private PHP keeps (published);
6. the text after `//` inside the callback's string (published): a string
   is no comment; 7. a comment and code in one save (published);
8. a comment in the editor package's import.hx (comments-only);
9. a type error (fails); 10. its fix together with a comment change
   (unchanged: after a failed build, a save is built); 11. a comment
   (comments-only);
12. a macro function added to a module (unchanged); 13. a comment while the
    project has a macro (unchanged); 14. the macro replaced by a `#if`
    block (unchanged); 15. a comment while a module has `#if` (unchanged);
16. the `#if` block replaced by a string that holds `{import` (unchanged);
    17. a comment while a module's text could import markup (unchanged:
    tink_hxx's `{import "file"}` would make another file's comments
    markup, so such a project is always built); 18. `wphx clean` while
    `wphx dev` runs, then that string removed and a comment changed
    (published): the live output is no longer what wphx dev published, so
    it builds and publishes again;
19. a byte that is not UTF-8 in a comment (fails: Haxe refuses the file);
    20. the comment restored (unchanged);
21. a comment ended by a lone `\r`, which Haxe counts as a line break
    (published: the plan's positions move); 22. its text changed
    (published: WordPress.hx counts columns across a lone `\r`, so the plan
    changes, and the scan refuses such a file); 23. a comment in another file
    (comments-only): the file the scan refuses holds no macro, so it stands
    for its bytes and the rule still holds for the others.

test-dev-unchanged-publish.py runs these checks after its own; a dedicated
CI step would be cleaner.
"""

from __future__ import annotations

import os
import subprocess
import sys
import tempfile
import time
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
warm = import_module("test-warm-server")

PACKAGE = SCRIPT_DIRECTORY.parent
UNCHANGED_NO_RELOAD = "nothing was published: the generation equals the live one; no reload"
MACRO = "\n\tpublic static macro function answer() return macro 1;\n"
CONDITIONAL = "\n#if php\nfinal class PhpOnly {}\n#end\n"
# A string that holds tink_hxx's markup import syntax: a project whose text could import markup gets no comment fast path.
IMPORT_TEXT = '\nfinal class Imports {\n\tpublic static final syntax = "{import \\"card\\"}";\n}\n'


def main() -> None:
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = (
        ["node", str(PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    )
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-comments-", dir=temporary_parent) as directory:
        checks = warm.Checks(executable, Path(directory).resolve())
        source = checks.dev / warm.SOURCE
        site, kitchen, counter, notes = source / "Site.hx", source / "Kitchen.hx", source / "Counter.hx", source / "Notes.hx"
        test = checks.dev / "test/warm/check/SiteTest.hx"
        editor_imports = source / "editor/import.hx"
        # The comments the steps edit, in place before the first build.
        warm.replace(site, "final class Site {", "// entry note 0\nfinal class Site {")
        warm.replace(kitchen, "// note 0\nfinal class Kitchen {", "// note 0\n/* block 0 */\n/** The kitchen, version 0. */\nfinal class Kitchen {")
        warm.replace(kitchen, "public static function label(title:String):String {", "public static function label(title:String):String { // why 0")
        warm.replace(kitchen, 'return "[" + title + "]";', 'return "[" + title + "] // x";')
        counter.write_text(counter.read_text(encoding="utf-8") + "// end 0", encoding="utf-8")
        warm.replace(test, "package warm.check;\n", "package warm.check;\n// test note 0\n")

        session = warm.Session(checks.executable, checks.dev, checks.environment)

        def step(name: str, edit, expect: str) -> None:
            before = len(session.events)
            log_start = len(checks.log.read_text(encoding="utf-8", errors="replace").splitlines())
            plugin_before = {path: (path.read_bytes(), path.stat().st_mtime_ns) for path in sorted((checks.dev / warm.OUTPUT).rglob("*")) if path.is_file()}
            started = time.monotonic()
            edit()
            index = session.settle(before)
            outcome = session.events[index]
            seconds = session.arrivals[index] - started
            payload = outcome.get("payload") if isinstance(outcome.get("payload"), dict) else {}
            compiled = any(value.get("event") == "stage-started" and value.get("stage") == "haxe-typing-and-plan" for value in session.events[before:index + 1])
            served = warm.requests(checks.log, log_start)
            problems: list[str] = []
            if expect == "fails":
                if outcome.get("event") != "build-retained":
                    problems.append(f"expected build-retained, got {outcome.get('event')}")
            elif outcome.get("event") != "build-published":
                problems.append(f"expected build-published, got {outcome.get('event')}")
            elif expect == "comments-only":
                if payload.get("reason") != "unchanged" or payload.get("detail") != "comments-only":
                    problems.append(f"expected the reason unchanged with the detail comments-only, got {payload.get('reason')} {payload.get('detail')}")
                if compiled or served:
                    problems.append(f"wphx dev compiled ({len(served)} compile-server requests)")
                decision = session.wait_for(lambda value: value.get("event") == "stage-skipped" and value.get("stage") == "watching", index)
                if session.events[decision].get("payload", {}).get("reason") != UNCHANGED_NO_RELOAD:
                    problems.append("expected no reload")
                after = {path: (path.read_bytes(), path.stat().st_mtime_ns) for path in sorted((checks.dev / warm.OUTPUT).rglob("*")) if path.is_file()}
                if after != plugin_before:
                    problems.append("a file under build/wordpress was written")
            else:
                if not compiled:
                    problems.append("wphx dev did not compile")
                if "detail" in payload:
                    problems.append(f"a compiled build carries the detail {payload.get('detail')}")
                if expect == "unchanged" and payload.get("reason") != "unchanged":
                    problems.append(f"expected the reason unchanged, got {payload.get('reason')}")
                if expect == "published" and payload.get("reason") == "unchanged":
                    problems.append("expected a publish, wphx dev published nothing")
            cold = checks.cold_build()
            if expect == "fails":
                if cold.returncode == 0:
                    problems.append("the cold wphx build passed a source that does not compile")
            elif cold.returncode != 0:
                problems.append(f"the cold wphx build exited {cold.returncode}: {cold.stderr.strip()[:2000]}")
            else:
                problems.extend(checks.compare(expect in ("comments-only", "unchanged")))
            print(f"  {name}: {outcome.get('event')} {payload.get('reason', '')} {payload.get('detail', '')} after {seconds:.2f} s", flush=True)
            checks.check(f"{name} ({expect}) matches a cold wphx build", problems)

        try:
            session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            cold = checks.cold_build()
            checks.check(
                "the initial build matches a cold wphx build",
                [f"the cold build exited {cold.returncode}: {cold.stderr.strip()[:2000]}"] if cold.returncode != 0 else checks.compare(False),
            )
            step("a line comment rewritten", lambda: warm.replace(kitchen, "// note 0", "// note 1"), "comments-only")
            step("a longer line comment, with letters outside ASCII", lambda: warm.replace(kitchen, "// note 1", "// note 1, now longer: é ü 日本"), "comments-only")

            def four_places() -> None:
                warm.replace(site, "// entry note 0", "// entry note 1")
                warm.replace(kitchen, "// why 0", "// why 1")
                warm.replace(test, "// test note 0", "// test note 1")
                warm.replace(counter, "// end 0", "// end 1")

            step("comments in the entry point, after code, in a test and at the end of a file, in one save", four_places, "comments-only")
            step("a block comment", lambda: warm.replace(kitchen, "/* block 0 */", "/* block 1 */"), "unchanged")
            step("the callback class's doc comment", lambda: warm.replace(kitchen, "version 0. */", "version 1. */"), "published")
            step("the text after // inside the callback's string", lambda: warm.replace(kitchen, '"] // x";', '"] // y";'), "published")

            def comment_and_code() -> None:
                warm.replace(kitchen, "// why 1", "// why 2")
                warm.replace(kitchen, '"] // y";', '"]";')

            step("a comment and code in one save", comment_and_code, "published")
            step(
                "a comment in the editor package's import.hx",
                lambda: warm.replace(editor_imports, "// Imports for every module", "// The imports for every module"),
                "comments-only",
            )
            step("a type error", lambda: warm.replace(kitchen, 'return "[" + title + "]";', "return 1;"), "fails")

            def fix_and_comment() -> None:
                warm.replace(kitchen, "return 1;", 'return "[" + title + "]";')
                warm.replace(kitchen, "// why 2", "// why 3")

            step("the error fixed together with a comment change", fix_and_comment, "unchanged")
            step("a comment after that", lambda: warm.replace(kitchen, "// why 3", "// why 4"), "comments-only")
            step("a macro function added to a module", lambda: warm.replace(notes, "\t}\n}\n", "\t}\n" + MACRO + "}\n"), "unchanged")
            step("a comment while the project has a macro", lambda: warm.replace(kitchen, "// why 4", "// why 5"), "unchanged")

            def macro_to_conditional() -> None:
                warm.replace(notes, MACRO, "")
                notes.write_text(notes.read_text(encoding="utf-8") + CONDITIONAL, encoding="utf-8")

            step("the macro replaced by a #if block", macro_to_conditional, "unchanged")
            step("a comment while a module has #if", lambda: warm.replace(kitchen, "// why 5", "// why 6"), "unchanged")
            step("the #if block replaced by a string that holds {import", lambda: warm.replace(notes, CONDITIONAL, IMPORT_TEXT), "unchanged")
            step("a comment while a module's text could import markup", lambda: warm.replace(kitchen, "// why 6", "// why 6b"), "unchanged")

            def clean_then_comment() -> None:
                cleaned = subprocess.run(
                    checks.executable + ["clean", "--project", str(checks.dev)], env=checks.environment, text=True, capture_output=True, check=False
                )
                if cleaned.returncode != 0:
                    raise SystemExit("wphx clean failed:\n" + cleaned.stdout + cleaned.stderr)
                warm.replace(notes, IMPORT_TEXT, "")
                warm.replace(kitchen, "// why 6b", "// why 7")

            step("wphx clean while wphx dev runs, then the string removed and a comment", clean_then_comment, "published")

            def latin1() -> None:
                kitchen.write_bytes(kitchen.read_bytes().replace(b"// why 7", b"// why caf\xe9"))

            step("a byte that is not UTF-8 in a comment", latin1, "fails")
            step("the comment restored", lambda: kitchen.write_bytes(kitchen.read_bytes().replace(b"// why caf\xe9", b"// why 7")), "unchanged")

            def replace_bytes(path: Path, old: bytes, new: bytes) -> None:
                # Bytes, not text: Python's text mode would turn the lone \r into \n.
                data = path.read_bytes()
                if data.count(old) != 1:
                    raise SystemExit(f"edit anchor {old!r} is not in {path} exactly once")
                path.write_bytes(data.replace(old, new))

            step("a comment ended by a lone \\r", lambda: replace_bytes(site, b"final class Site {\n", b"final class Site {\n\t// lone 0\r"), "published")
            step("the text of that comment", lambda: replace_bytes(site, b"// lone 0\r", b"// lone 0, now longer\r"), "published")
            step("a comment in another file while that one cannot be classified", lambda: warm.replace(kitchen, "// why 7", "// why 8"), "comments-only")
        finally:
            status = session.stop()
            checks.check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])
        if checks.failures:
            raise SystemExit("dev comment-save checks failed:\n" + "\n".join(checks.failures))
    print("dev comment-save checks passed")


if __name__ == "__main__":
    main()
