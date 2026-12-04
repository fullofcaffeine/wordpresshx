#!/usr/bin/env python3
"""Check wordpresshx.api, the typed WordPress API for plugin code.

The API lives in project-api/wordpresshx/api/. Its public modules (Posts,
Post, PostQuery, PostType, PostStatus, SiteInfo) use only Haxe types; the PHP
backend is in wordpresshx.api._php, compiled only for the PHP target. This
script checks, with fixtures in test/wordpress-api/:

1. Backend neutrality. Every public module types for the Haxe interpreter,
   where Haxe refuses the `php` package and the `#if php` backend does not
   exist, so no public signature can name a PHP type. A fixture whose public
   function returns `php.NativeArray`, compiled the same way, fails.
2. One signature in every compile. The fixtures type in the target-less
   compile that `wphx` and an editor run (`--no-output`, no `-php`),
   including `type: Post` beside the imported `Post` typedef, and an entry
   class named `Site`, as `wphx new` names it, that imports `SiteInfo`.
3. Wrong argument types are compile errors at the line that causes them; the
   line, the source text under the error and the message are written below
   by hand.
4. The markup package cannot use the API: the check that the reflaxe.php
   compile of the markup package runs (WordPress.rejectApiInMarkup) reports a
   positioned error. test-plugin-markup.py checks it in the real markup
   compile, where it must come before reflaxe.php's own error.
5. Narrowing. apitest.Driver is compiled by the stock Haxe PHP target with a
   php-prefix, as the private runtime is, and run against harness.php, whose
   stand-ins return values of every wrong type, posts of other types and
   statuses, and drafts the user may or may not read. Its output and the
   calls it makes are written below by hand. It runs on the host's PHP and
   in the pinned PHP 7.4 and 8.4 images (docker/images.lock.json); a PHP
   notice or warning fails it.

test-first-vertical.py checks the same API in WordPress 7.0, through the
Recipe Cards routes.
"""

from __future__ import annotations

import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
REPOSITORY = PACKAGE.parents[1]
API = PACKAGE / "project-api"
FIXTURES = PACKAGE / "test/wordpress-api"
ERROR = re.compile(r"^(?P<path>[^:]+\.hx):(?P<line>\d+): characters (?P<start>\d+)-(?P<end>\d+) : (?P<message>.*)$")

# case: (line, source text under the error range, message). Haxe's own
# messages for a value of the wrong type, an unknown field and an extra
# argument.
NEGATIVE_CASES: dict[str, tuple[int, str, str]] = {
    "TypeAsString": (7, '"post"', "String should be Null<wordpresshx.api.PostType>"),
    "LimitAsString": (7, '"5"', "String should be Null<Int>"),
    # The old name of `limit`: there is no pagination yet.
    "UnknownField": (7, "perPage", "{ perPage : Int } has extra field perPage"),
    "IdAsString": (7, '"7"', "String should be Int"),
    "SiteInfoOption": (7, '"blogname"', "Too many arguments"),
}

MARKUP_MESSAGE = (
    "acme.site.markup.LatestCard uses wordpresshx.api.Posts, but reflaxe.php compiles acme.site.markup.LatestCard into "
    "the plugin's public PHP, and wordpresshx.api runs only in code that stock Haxe compiles. Call it from a hook "
    "callback, route handler or settings sanitizer; a markup function receives WordPress data only as parameters "
    "(block attributes and settings) for now"
)

# What apitest.Driver prints against harness.php, derived by hand from the
# stand-ins' values and the rules in Posts, PhpPosts and SiteInfo:
# - query typed: of the 17 items, ID 3 is kept; '4' is a string; PHP_INT_MAX,
#   2147483648 and 0 are outside 1..2147483647, while 2147483647 is kept; ID 5
#   keeps its post with title and slug "" (an array and an int); the
#   attachment, the trashed post, the custom type and the null type are
#   outside PostType or PostStatus; the draft 17 is dropped (read_post false)
#   and the private 9 kept (read_post true); a plain object, null, a string and
#   an int are not WP_Post objects.
# - limit 500 reads 100 and limit 0 reads 1; no limit reads 10.
# - a get_posts result that is not an array is no posts.
# - get: 7 is published; 8 has no post; 0 and -1 are not positive, so
#   get_post is not called; the revision 10, the attachment 11 and the custom
#   type 12 are outside PostType; the draft 13 is not readable; the future 14
#   is readable; the trashed 15 is outside PostStatus although read_post
#   would allow it.
# - name is the stored text; the tagline stand-in returns the int 42, read
#   as "".
EXPECTED_OUTPUT = [
    'query typed: [3|post|publish|Lemon <b>pancakes</b> & "syrup"|lemon, 2147483647|post|publish|largest|l, 5|post|publish||, 9|post|private|mine|m]',
    "query default: [41|post|publish|default|d]",
    "query page draft over limit: [30|page|draft|page draft|pd]",
    "query zero limit: [40|post|publish|one|o]",
    "query not an array: []",
    "get 7: 7|post|publish|Seven|seven",
    "get 8: null",
    "get 0: null",
    "get -1: null",
    "get 10: null",
    "get 11: null",
    "get 12: null",
    "get 13: null",
    "get 14: 14|post|future|soon|s",
    "get 15: null",
    "name: Harness & <Co>",
    "description: ",
    "heading: Harness & <Co>: ",
]


def query(post_type: str, status: str, number: str) -> list[object]:
    """The get_posts call of Posts.query: every argument a string, newest first."""
    return ["get_posts", [{"post_type": post_type, "post_status": status, "numberposts": number, "orderby": "date", "order": "DESC"}]]


# The WordPress calls, in order. current_user_can runs only for a post whose
# type and status are allowed and whose status is not publish.
EXPECTED_CALLS = [
    query("post", "publish", "5"),
    ["current_user_can", ["read_post", 17]],
    ["current_user_can", ["read_post", 9]],
    query("post", "publish", "10"),
    query("page", "draft", "100"),
    ["current_user_can", ["read_post", 30]],
    query("post", "publish", "1"),
    query("post", "future", "10"),
    ["get_post", [7]],
    ["get_post", [8]],
    ["get_post", [10]],
    ["get_post", [11]],
    ["get_post", [12]],
    ["get_post", [13]],
    ["current_user_can", ["read_post", 13]],
    ["get_post", [14]],
    ["current_user_can", ["read_post", 14]],
    ["get_post", [15]],
    ["get_option", ["blogname", ""]],
    ["get_option", ["blogdescription", ""]],
    ["get_option", ["blogname", ""]],
    ["get_option", ["blogdescription", ""]],
]


def haxe(*arguments: str, cwd: Path = FIXTURES) -> subprocess.CompletedProcess[str]:
    return subprocess.run(["haxe", *arguments], cwd=cwd, text=True, capture_output=True, check=False)


def require(condition: bool, message: str) -> None:
    if not condition:
        raise SystemExit(message)


def check_neutrality(scratch: Path) -> None:
    # An empty working directory, so include() finds no module outside the class paths.
    result = haxe("-cp", str(API), "--interp", "--no-output", "--macro", "include('wordpresshx.api')", cwd=scratch)
    require(result.returncode == 0, f"wordpresshx.api does not type for the Haxe interpreter:\n{result.stderr}")
    leak = haxe("-cp", "leak", "--interp", "--no-output", "leak.LeakyApi")
    require(
        leak.returncode != 0 and "You cannot access the php package while targeting eval (for php.NativeArray)" in leak.stderr,
        f"a public signature that names a PHP type typed for the interpreter:\n{leak.stderr}",
    )


def check_target_less_typing() -> None:
    for module in ("apitest.Driver", "acme.site.Site"):
        result = haxe("-cp", str(API), "-cp", "src", "--no-output", module)
        require(result.returncode == 0, f"{module} does not type without a target:\n{result.stderr}")


def first_error(result: subprocess.CompletedProcess[str], subject: str) -> re.Match[str]:
    require(result.returncode != 0, f"{subject}: compiled, but a positioned error was expected")
    first = result.stderr.strip().splitlines()[0] if result.stderr.strip() else ""
    match = ERROR.match(first)
    require(match is not None, f"{subject}: error has no Haxe source position:\n{result.stderr}")
    return match


def check_negative(case: str, line: int, token: str, message: str) -> None:
    match = first_error(haxe("-cp", str(API), "-cp", "src", "--no-output", f"negative.{case}"), case)
    path = f"src/negative/{case}.hx"
    require(match["path"] == path and int(match["line"]) == line, f"{case}: error at {match['path']}:{match['line']}, expected {path}:{line}")
    source_line = (FIXTURES / path).read_text(encoding="utf-8").splitlines()[line - 1]
    covered = source_line[int(match["start"]) - 1 : int(match["end"]) - 1]
    require(covered == token, f"{case}: error range covers {covered!r}, expected {token!r}")
    require(match["message"] == message, f"{case}: unexpected message:\n  actual:   {match['message']}\n  expected: {message}")


def check_markup_refusal() -> None:
    # The arguments the markup compile gives this check (PluginMarkupCompiler):
    # the project's source root as reflaxe_php_source_root, and reflaxe.php's
    # own define, under which `php` is not defined.
    result = haxe(
        "-cp", str(API), "-cp", "markup", "--no-output",
        "-D", "reflaxe_php",
        "-D", f"reflaxe_php_source_root={FIXTURES / 'markup'}",
        "--macro", "wordpresshx.WordPress.rejectApiInMarkup()",
        "acme.site.markup.LatestCard",
    )  # fmt: skip
    match = first_error(result, "markup use of wordpresshx.api")
    require(
        match["path"] == "markup/acme/site/markup/LatestCard.hx" and match["line"] == "8",
        f"markup refusal points at {match['path']}:{match['line']}",
    )
    require(match["message"] == MARKUP_MESSAGE, f"unexpected markup refusal:\n  actual:   {match['message']}\n  expected: {MARKUP_MESSAGE}")


def php_images() -> list[str]:
    images = json.loads((REPOSITORY / "docker/images.lock.json").read_text(encoding="utf-8"))["images"]
    return [images["php74Floor"]["reference"], images["php84Cli"]["reference"]]


def check_narrowing(scratch: Path) -> int:
    output = scratch / "driver"
    result = haxe(
        "-cp", str(API), "-cp", "src", "-main", "apitest.Driver", "-php", str(output),
        "-D", "php-prefix=wphx_internal.ptest", "-dce", "full",
    )  # fmt: skip
    require(result.returncode == 0, f"apitest.Driver does not compile to PHP:\n{result.stderr}")
    harness = scratch / "harness.php"
    harness.write_bytes((FIXTURES / "harness.php").read_bytes())
    runs = [["php", str(harness), str(output / "index.php")]]
    for image in php_images():
        runs.append(
            [
                "docker", "run", "--rm", "--network", "none",
                "--mount", f"type=bind,src={scratch},dst=/work,readonly",
                image, "php", "/work/harness.php", "/work/driver/index.php",
            ]
        )  # fmt: skip
    for command in runs:
        executed = subprocess.run(command, text=True, capture_output=True, check=False)
        label = command[0] if command[0] == "php" else command[-4]
        require(executed.returncode == 0, f"{label}: the harness exited {executed.returncode}:\n{executed.stdout}\n{executed.stderr}")
        lines = executed.stdout.rstrip("\n").split("\n")
        require(lines[:-1] == EXPECTED_OUTPUT, f"{label}: unexpected output:\n" + "\n".join(lines[:-1]))
        calls = json.loads(lines[-1])
        require(calls == EXPECTED_CALLS, f"{label}: unexpected WordPress calls:\n{json.dumps(calls)}")
    return len(runs)


def main() -> None:
    version = haxe("--version").stdout.strip()
    require(version == "4.3.7", f"the wordpresshx.api test requires Haxe 4.3.7, found {version}")
    fixtures = sorted(path.stem for path in (FIXTURES / "src/negative").glob("*.hx"))
    require(fixtures == sorted(NEGATIVE_CASES), f"negative fixture files and expectations differ: {fixtures} vs {sorted(NEGATIVE_CASES)}")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-wordpress-api-") as raw:
        scratch = Path(raw)
        check_neutrality(scratch)
        check_target_less_typing()
        for case, (line, token, message) in NEGATIVE_CASES.items():
            check_negative(case, line, token, message)
        check_markup_refusal()
        php_runs = check_narrowing(scratch)
    print(
        "wordpresshx.api passed: public modules type without PHP, one signature in the target-less compile, "
        f"{len(NEGATIVE_CASES)} positioned argument errors, the markup refusal, and narrowing on {php_runs} PHP runtimes"
    )


if __name__ == "__main__":
    main()
