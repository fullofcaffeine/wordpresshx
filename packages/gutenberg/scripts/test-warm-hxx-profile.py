#!/usr/bin/env python3
"""Check that a warm Haxe compile server applies a changed browser HXX catalog to every module that uses it.

Run it from anywhere; it needs the Lix `haxe` shim on PATH and `lix download`
done in packages/gutenberg. packages/gutenberg/scripts/test-hxx.sh runs it.

`BrowserHxxProfile.current()` reads the exact profile's catalog files once
per compile. A compile server (`haxe --wait`) reuses a cached module unless
one of that module's own dependencies changed, so every module whose browser
HXX the catalog checked must depend on the catalog files, not only the first
module of a compile that read them; otherwise a module typed in an earlier
request keeps being accepted under the old catalog. wphx dev keeps SDK modules
such as `EditorSidebar` cached on its server for the whole session.

The test compiles a small program with the Gutenberg HXX profile
(profiles/hxx-common.hxml) and a copy of the profile's base catalog on a
later class path, which `Context.resolvePath` searches first. `First` lowers
a plain element and is typed first; `Second` uses `<Button>` with a child.
Each step compiles once through one compile server and once without one,
with the same arguments:

1. the copy as the SDK has it: both compiles pass and write the same TSX
   (`diff -r`);
2. the copy says `Button` takes no children: both compiles must fail with
   the same error lines. A server whose `Second` did not depend on the
   catalog would reuse it and pass;
3. the copy as at first again: both pass and write the same TSX.

The oracle is the compile without a server.
"""

from __future__ import annotations

import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import time
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
CATALOG = "wordpress/hx/gutenberg/profile/wp70-release.browser-hxx.json"

FIRST = """package warm;

import wordpress.hx.gutenberg.browser.BrowserNode;

class First {
\tpublic static function view():BrowserNode {
\t\treturn <p>First</p>;
\t}
}
"""

SECOND = """package warm;

import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.components.Button;

class Second {
\tpublic static function view():BrowserNode {
\t\treturn <Button>Second</Button>;
\t}
}
"""

MAIN = """package warm;

class Main {
\tpublic static function main():Void {
\t\tFirst.view();
\t\tSecond.view();
\t}
}
"""


def lix_shim() -> str:
    lix = shutil.which("lix")
    if lix is None or not (Path(lix).parent / "haxe").exists():
        raise SystemExit("the warm HXX profile check requires lix and its haxe shim on PATH")
    return str(Path(lix).parent / "haxe")


def free_port() -> int:
    with socket.socket() as probe:
        probe.bind(("127.0.0.1", 0))
        return probe.getsockname()[1]


def errors(result: subprocess.CompletedProcess[str]) -> list[str]:
    return [line for line in (result.stderr + result.stdout).splitlines() if line.strip() and " : Warning : " not in line]


def main() -> None:
    haxe = lix_shim()
    temporary_parent = Path(os.environ.get("TMPDIR", "/tmp")).resolve()
    failures: list[str] = []
    # Genes refuses an output path below a symbolic link, such as macOS's /var/folders.
    with tempfile.TemporaryDirectory(prefix="wordpresshx-warm-hxx-", dir=temporary_parent) as raw:
        scratch = Path(raw).resolve()
        source = scratch / "src/warm"
        source.mkdir(parents=True)
        (source / "First.hx").write_text(FIRST, encoding="utf-8")
        (source / "Second.hx").write_text(SECOND, encoding="utf-8")
        (source / "Main.hx").write_text(MAIN, encoding="utf-8")
        catalog = scratch / "profile" / CATALOG
        catalog.parent.mkdir(parents=True)
        original = (PACKAGE / "src" / CATALOG).read_text(encoding="utf-8")
        catalog.write_text(original, encoding="utf-8")
        document = json.loads(original)
        button = [component for component in document["components"] if component["tag"] == "Button"]
        if len(button) != 1 or button[0]["children"] != "optional":
            raise SystemExit("the base catalog no longer admits Button with optional children; update this test")
        button[0]["children"] = "forbidden"
        childless = json.dumps(document, indent=2) + "\n"
        output = scratch / "out"
        arguments = [
            "profiles/hxx-common.hxml",
            "-cp",
            str(scratch / "src"),
            "-cp",
            str(scratch / "profile"),
            "-main",
            "warm.Main",
            "-js",
            str(output / "index.tsx"),
        ]
        port = free_port()
        server = subprocess.Popen(
            [haxe, "--wait", str(port)], cwd=PACKAGE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True
        )
        try:
            for _ in range(300):
                if subprocess.run([haxe, "--connect", str(port), "-version"], cwd=PACKAGE, capture_output=True).returncode == 0:
                    break
                time.sleep(0.1)
            else:
                raise SystemExit("the Haxe compile server did not answer")

            def compile(connect: bool, snapshot: Path) -> subprocess.CompletedProcess[str]:
                shutil.rmtree(output, ignore_errors=True)
                output.mkdir()
                result = subprocess.run(
                    [haxe, *(["--connect", str(port)] if connect else []), *arguments], cwd=PACKAGE, text=True, capture_output=True
                )
                shutil.copytree(output, snapshot)
                return result

            steps = [("the catalog as the SDK has it", original, False), ("Button takes no children", childless, True),
                     ("the catalog as at first again", original, False)]
            for index, (name, text, fails) in enumerate(steps, start=1):
                if catalog.read_text(encoding="utf-8") != text:
                    catalog.write_text(text, encoding="utf-8")
                warm = compile(True, scratch / f"warm-{index}")
                cold = compile(False, scratch / f"cold-{index}")
                problems: list[str] = []
                if fails:
                    if warm.returncode == 0 or cold.returncode == 0:
                        problems.append(f"expected both compiles to fail; warm exit {warm.returncode}, cold exit {cold.returncode}")
                    elif errors(warm) != errors(cold):
                        problems.append("the error lines differ:\n  warm: " + "\n  warm: ".join(errors(warm)) + "\n  cold: " + "\n  cold: ".join(errors(cold)))
                elif warm.returncode != 0 or cold.returncode != 0:
                    problems.append(f"warm exit {warm.returncode}, cold exit {cold.returncode}:\n" + "\n".join(errors(warm) + errors(cold))[:3000])
                else:
                    tree = subprocess.run(["diff", "-r", str(scratch / f"warm-{index}"), str(scratch / f"cold-{index}")], text=True, capture_output=True)
                    if tree.returncode != 0:
                        problems.append("diff -r of the warm and cold TSX:\n" + tree.stdout[:3000])
                if problems:
                    failures.append(f"{index}. {name}: " + "; ".join(problems))
                    print(f"✗ {index}. {name}\n  " + "\n  ".join(problems), flush=True)
                else:
                    print(f"✓ {index}. {name}", flush=True)
        finally:
            # The Lix shim runs the server as its child: stop the whole process group.
            os.killpg(server.pid, signal.SIGTERM)
            server.wait(timeout=30)
    if failures:
        raise SystemExit("warm HXX profile checks failed:\n" + "\n".join(failures))
    print("warm HXX profile checks passed")


if __name__ == "__main__":
    main()
    sys.exit(0)
