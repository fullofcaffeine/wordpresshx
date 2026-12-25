#!/usr/bin/env python3
"""Check that `wphx dev` publishes save after save in a plugin with a block and an editor entry.

Run it after `npm --prefix packages/cli run build`:

    python3 packages/cli/scripts/test-dev-block-saves.py [<wphx executable>]

The default executable is packages/cli/build/wphx.js, run with node.
CI runs this script in the dev-saves lane of the haxe job.

A build of `wphx dev` has several Haxe compiles: the typing compile, the
settings check, the private PHP and one for each editor script. Their defines
differ. When they took turns on one compile server, they shared its macro
interpreter, and Haxe then kept the static variables of a macro class from
one build to the next. The block registry did: from the second or third save
on, every build failed with "WPX6111: duplicate block registration".
Each kind of compile now has a server of its own (RequestServers).

The test takes the plugin of test-warm-server.py (a hook callback, a REST
route and a settings page) and adds a static block and an `Editor.onLoad`
function that stands in the class of the block's views, so that both editor
compiles run the block macros. It runs `wphx dev --services=none --json` and
saves five times: a text in the block's view, an asset, another text, an
asset, and the block's title in the entry point. After each save wphx dev must
publish, on the same servers, what a cold `wphx build` of the same source
publishes, compared as test-warm-server.py does.
"""

from __future__ import annotations

import os
import sys
import tempfile
from importlib import import_module
from pathlib import Path

SCRIPT_DIRECTORY = Path(__file__).resolve().parent
sys.path.insert(0, str(SCRIPT_DIRECTORY))
warm = import_module("test-warm-server")

PACKAGE = SCRIPT_DIRECTORY.parent

NOTE = """package warm.check.editor;

final class Note {
\t@:wpSource(wordpress.hx.gutenberg.block.AttributeSource.Text)
\t@:wpSelector(".warm-note")
\t@:wpDefault("")
\tpublic final message:String;

\tfunction new(message:String) {
\t\tthis.message = message;
\t}
}
"""

VIEWS = """package warm.check.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

final class NoteViews {
\tpublic static function start():Void {}

\tpublic static function edit(props:EditProps<Note>):BrowserNode {
\t\treturn <div {...BlockProps.edit({className: "warm-block"})}>
\t\t\t<PlainText
\t\t\t\tariaLabel="Message 0"
\t\t\t\tonChange={next -> EditAttributes.set(props, selected -> selected.message, next)}
\t\t\t\tvalue={props.attributes.message}
\t\t\t/>
\t\t</div>;
\t}

\tpublic static function save(props:SaveProps<Note>):BrowserNode {
\t\treturn <div {...BlockProps.save({className: "warm-block"})}><p class="warm-note">{props.attributes.message}</p></div>;
\t}
}
"""

DECLARED = """WordPress.plugin({
\t\tblocks: [
\t\t\tBlocks.staticBlock(warm.check.editor.Note, {
\t\t\t\ttitle: "Note 0",
\t\t\t\tcategory: Text,
\t\t\t\tedit: warm.check.editor.NoteViews.edit,
\t\t\t\tsave: warm.check.editor.NoteViews.save
\t\t\t})
\t\t],
\t\teditor: [Editor.onLoad(warm.check.editor.NoteViews.start)],
"""


def main() -> None:
    argument = sys.argv[1] if len(sys.argv) > 1 else None
    executable = (
        ["node", str(PACKAGE / "build/wphx.js")] if argument is None else [str(Path(argument).resolve()) if os.sep in argument else argument]
    )
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    with tempfile.TemporaryDirectory(prefix="wordpresshx-dev-blocks-", dir=temporary_parent) as directory:
        checks = warm.Checks(executable, Path(directory).resolve())
        source = checks.dev / warm.SOURCE
        site, views = source / "Site.hx", source / "editor/NoteViews.hx"
        warm.write(source / "editor/Note.hx", NOTE)
        warm.write(views, VIEWS)
        warm.replace(site, "WordPress.plugin({\n", DECLARED)
        session = warm.Session(checks.executable, checks.dev, checks.environment)

        running: list[int] = []

        def save(name: str, edit) -> None:
            start = len(session.events)
            edit()
            index = session.settle(start)
            events = session.events[start : index + 1]
            problems = []
            if any(value.get("event") == "compiler-server-ready" for value in events):
                problems.append("wphx dev replaced its compile server, whose new cache would hide what the step checks")
            if warm.compile_server_groups(checks.dev, session.process.pid) != running:
                problems.append("wphx dev replaced the compile server of a request")
            if session.events[index].get("event") != "build-published":
                failed = [value["payload"]["diagnostic"]["message"] for value in events if value.get("status") == "failed" and value.get("event") == "diagnostic"]
                problems.append(f"wphx dev did not publish: {failed}")
            else:
                cold = checks.cold_build()
                if cold.returncode != 0:
                    problems.append(f"the cold wphx build failed: {(cold.stdout + cold.stderr)[-2000:]}")
                else:
                    problems += checks.compare(session.events[index]["payload"].get("reason") == "unchanged")
            checks.check(name, problems)

        try:
            ready = session.wait_for(lambda value: value.get("event") == "watch-ready", 0)
            if not any(value.get("event") == "build-published" for value in session.events[:ready]):
                raise SystemExit(f"the first build of wphx dev did not publish: {session.events[-10:]}")
            # Typing, settings check, private PHP, block script and editor extensions.
            running += warm.compile_server_groups(checks.dev, session.process.pid)
            checks.check("each kind of compile has a server", [] if len(running) == 5 else [f"expected 5 compile servers, found {running}"])
            save("a text in the block's view", lambda: warm.replace(views, "Message 0", "Message 1"))
            save("an asset", lambda: warm.write(checks.dev / "assets/one.txt", "one\n"))
            save("another text in the view", lambda: warm.replace(views, "Message 1", "Message 2"))
            save("another asset", lambda: warm.write(checks.dev / "assets/two.txt", "two\n"))
            save("the block's title in the entry point", lambda: warm.replace(site, "Note 0", "Note 1"))
        finally:
            status = session.stop()
        checks.check("Ctrl-C stops wphx dev", [] if status == 130 else [f"wphx dev exited {status}"])
    if checks.failures:
        raise SystemExit("block save checks failed:\n" + "\n".join(checks.failures))
    print("block save checks passed")


if __name__ == "__main__":
    main()
