#!/usr/bin/env python3
"""Count the authored code of Recipe Cards in Haxe and in its PHP+JS twin.

The Haxe side is examples/first-vertical. The twin is
benchmarks/recipe-cards-php, written by hand from the example's behavior
description. benchmarks/README.md says how the twin was written and what the
numbers mean.

Usage:
    python3 benchmarks/count-density.py           # the capability table
    python3 benchmarks/count-density.py --files   # also each file and part
    python3 benchmarks/count-density.py --json    # everything as JSON
    python3 benchmarks/count-density.py --self-test

What counts
-----------
SIDES below lists each side's authored files and the capability each belongs
to. Two Haxe files declare several capabilities, so PARTS splits them by
named declaration. Every other tracked file under a side's root must be in
EXCLUDED with a reason: lock files, files that wphx writes, tests,
documentation and ignore files. A listed file that Git does not track is an
error, and so is a tracked file that is neither listed nor excluded. Build
output is ignored by Git, so it is never seen.

The tokenizer
-------------
One lexical tokenizer counts every language (Haxe, PHP, JavaScript with JSX,
JSON). It reads the text from left to right and, at each position, takes the
first of these rules that matches:

1. Whitespace is skipped.
2. Comments are skipped: `//` to the end of the line, `/* ... */`, and in
   PHP also `#` to the end of the line. One exception: in the first comment
   of the main plugin file, each plugin header line that WordPress reads
   (`Plugin Name: Recipe Cards`, `Version: 0.1.0` and the other keys in
   HEADER_KEYS) counts 3 tokens, the key, the colon and the value, as the
   same member counts in JSON. The rest of that comment does not count.
3. A string literal ('...', "...", or a JavaScript `...` template) counts as
   one token, with two exceptions:
   - Markup in a string counts as markup. When the text of a string contains
     an HTML tag (`<` followed by a letter or `/`), that text is tokenized
     with these same rules instead, so `'<p class="x">%s</p>'` in PHP counts
     about as many tokens as `<p class="x">{x}</p>` in HXX or JSX.
   - Interpolation counts as code. `$name` and `${expression}` in a Haxe
     single-quoted string, `$name` and `{$expression}` in a PHP
     double-quoted string, and `${expression}` in a JavaScript template each
     add the tokens of the name or expression.
4. A number counts as one token (`30`, `28.349523125`, `0x1F`).
5. A name counts as one token: a keyword, an identifier, or a PHP
   `$variable`.
6. An operator counts as one token, taking the longest match in OPERATORS,
   for example `<?php`, `=>`, `->`, `::`, `===`, `...` and Haxe's metadata
   mark `@:`.
7. Any other character counts as one token: `(`, `)`, `{`, `}`, `[`, `]`,
   `;`, `,`, `.`, `:`, `<`, `>`, `/`, `=`, `!`, `+` and so on.

So markup counts the same way in JSX, in HXX and in HTML inside a PHP
string: `<`, the tag name, each attribute name, `=`, each quoted value,
braces, `/`, `>`, and each word and punctuation mark of the text.

A line counts when at least one token is on it, so blank lines and comment
lines do not count. An import line is a line whose first token is `import`,
`using`, `use` or `require_once`; the report gives their tokens separately,
because they are part of the totals but say little about the API.

Parts
-----
A part starts at the first line that its pattern matches and ends on the line
where its declaration ends: the first `;` outside brackets, or the `}` or `]`
that closes the brackets it opened. The lines of a part belong to the part's
capability; the other lines of the file belong to the file's capability.
"""

from __future__ import annotations

import argparse
import json
import re
import subprocess
import sys
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

CAPABILITIES = ("hooks", "rest", "block", "settings", "plugin", "config")
TITLES = {
    "hooks": "Action and filter",
    "rest": "REST routes",
    "block": "Dynamic block",
    "settings": "Settings page",
    "plugin": "Plugin declaration",
    "config": "Project config",
}

# The authored files of each side, relative to the side's root, with their
# capability. "plugin" is code that is not one capability's: the plugin
# declaration or header, and code shared by several capabilities.
SIDES = {
    "haxe": {
        "root": "examples/first-vertical",
        "main": None,
        "files": {
            "src/recipe/cards/Site.hx": "plugin",
            "src/recipe/cards/Kitchen.hx": "plugin",
            "src/recipe/cards/editor/Editor.hx": "block",
            "src/recipe/cards/editor/RecipeAttributes.hx": "block",
            "src/recipe/cards/editor/RecipeEditor.hx": "block",
            "src/recipe/cards/markup/RecipeCard.hx": "block",
            "src/recipe/cards/markup/SettingsIntro.hx": "settings",
            "wordpress-hx.json": "config",
            "package.json": "config",
            ".haxerc": "config",
        },
    },
    "twin": {
        "root": "benchmarks/recipe-cards-php",
        "main": "recipe-cards.php",
        "files": {
            "recipe-cards.php": "plugin",
            "includes/hooks.php": "hooks",
            "includes/rest-api.php": "rest",
            "includes/block.php": "block",
            "includes/settings.php": "settings",
            "src/recipe/block.json": "block",
            "src/recipe/index.js": "block",
            "src/recipe/render.php": "block",
            "package.json": "config",
        },
    },
}

# Parts of the Haxe files that declare several capabilities: (file,
# capability, pattern of the part's first line).
PARTS = (
    ("src/recipe/cards/Site.hx", "settings", r"^import recipe\.cards\.markup\.SettingsIntro;"),
    ("src/recipe/cards/Site.hx", "hooks", r"^\s*hooks:"),
    ("src/recipe/cards/Site.hx", "rest", r"^\s*routes:"),
    ("src/recipe/cards/Site.hx", "settings", r"^\s*settingsPages:"),
    ("src/recipe/cards/Kitchen.hx", "rest", r"^typedef Conversion\b"),
    ("src/recipe/cards/Kitchen.hx", "rest", r"^typedef KitchenStatus\b"),
    ("src/recipe/cards/Kitchen.hx", "hooks", r"\bRECIPE_PREFIX ="),
    ("src/recipe/cards/Kitchen.hx", "rest", r"\bGRAMS_PER_OUNCE ="),
    ("src/recipe/cards/Kitchen.hx", "settings", r"\bFOOTER_LENGTH ="),
    ("src/recipe/cards/Kitchen.hx", "hooks", r"\bstatic var opened\b"),
    ("src/recipe/cards/Kitchen.hx", "hooks", r"\bfunction open\("),
    ("src/recipe/cards/Kitchen.hx", "hooks", r"\bfunction labelRecipe\("),
    ("src/recipe/cards/Kitchen.hx", "rest", r"\bfunction convert\("),
    ("src/recipe/cards/Kitchen.hx", "rest", r"\bfunction status\("),
    ("src/recipe/cards/Kitchen.hx", "settings", r"\bfunction cleanFooter\("),
    ("src/recipe/cards/Kitchen.hx", "settings", r"\bfunction keepShowTime\("),
)

# Tracked files under a side's root that do not count, with the reason.
EXCLUDED = {
    "haxe": {
        "README.md": "documentation",
        ".gitignore": "ignore list, not code",
        "assets/.gitkeep": "empty placeholder",
        "package-lock.json": "lock file",
        ".wphx/project.lock.json": "lock file that wphx writes",
        ".wphx/bootstrap/project.hxml": "compiler arguments that wphx writes and keeps",
        "test/recipe/cards/SiteTest.hx": "unit test from wphx new; the twin has no unit tests",
    },
    "twin": {
        ".gitignore": "ignore list, not code",
        "package-lock.json": "lock file",
    },
}

OPERATORS = sorted(
    (
        "<?php", "?>", "===", "!==", "...", "??=", "**=", "<=>",
        "=>", "->", "::", "==", "!=", "<=", ">=", "&&", "||", "??", "?.",
        "++", "--", "+=", "-=", "*=", "/=", ".=", "%=", "|=", "&=", "@:",
    ),
    key=len,
    reverse=True,
)

# The plugin header keys that WordPress reads (get_plugin_data in
# wp-admin/includes/plugin.php).
HEADER_KEYS = (
    "Plugin Name", "Plugin URI", "Description", "Version", "Requires at least",
    "Requires PHP", "Author", "Author URI", "License", "License URI",
    "Text Domain", "Domain Path", "Network", "Update URI", "Requires Plugins",
)

WHITESPACE = re.compile(r"\s+")
NUMBER = re.compile(r"0[xX][0-9a-fA-F]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?")
NAME = re.compile(r"\$?[A-Za-z_][A-Za-z0-9_]*")
INTERPOLATED_NAME = re.compile(r"\$[A-Za-z_][A-Za-z0-9_]*")
MARKUP = re.compile(r"<[A-Za-z/]")
HEADER_FIELD = re.compile(r"^[\s*]*(" + "|".join(HEADER_KEYS) + r"):\s*\S")

IMPORT_WORDS = ("import", "using", "use", "require_once")

Token = tuple[int, str]


def language(path: str) -> str:
    name = Path(path).name
    suffix = Path(path).suffix
    if suffix == ".hx":
        return "hx"
    if suffix == ".php":
        return "php"
    if suffix in (".js", ".jsx", ".mjs"):
        return "js"
    if suffix == ".json" or name == ".haxerc":
        return "json"
    raise ValueError(f"no tokenizer rules for {path}")


def string_end(text: str, start: int) -> int:
    """The index just after the string literal that starts at text[start]."""
    quote = text[start]
    index = start + 1
    while index < len(text):
        if text[index] == "\\":
            index += 2
            continue
        if text[index] == quote:
            return index + 1
        index += 1
    raise ValueError(f"unterminated string at offset {start}")


def interpolations(body: str, quote: str, lang: str) -> list[str]:
    """The code interpolated into a string body, as source text."""
    if (lang, quote) not in (("hx", "'"), ("php", '"'), ("js", "`")):
        return []
    pieces = []
    index = 0
    while index < len(body):
        if body[index] == "\\":
            index += 2
            continue
        opener = body[index : index + 2]
        if opener == ("{$" if lang == "php" else "${"):
            depth, end = 0, index + 1
            while end < len(body):
                depth += {"{": 1, "}": -1}.get(body[end], 0)
                if depth == 0:
                    break
                end += 1
            pieces.append(body[index + (1 if lang == "php" else 2) : end])
            index = end + 1
            continue
        match = INTERPOLATED_NAME.match(body, index) if lang != "js" else None
        if match:
            pieces.append(match.group(0) if lang == "php" else match.group(0)[1:])
            index = match.end()
            continue
        index += 1
    return pieces


def tokenize(text: str, lang: str, first_line: int = 1, header: bool = False) -> list[Token]:
    """The (line, token) pairs of text; the module docstring gives the rules."""
    tokens: list[Token] = []
    index = 0
    line = first_line

    def advance(to: int) -> None:
        nonlocal index, line
        line += text.count("\n", index, to)
        index = to

    while index < len(text):
        character = text[index]
        match = WHITESPACE.match(text, index)
        if match:
            advance(match.end())
            continue
        if lang != "json" and (
            text.startswith("//", index)
            or (lang == "php" and character == "#" and not text.startswith("#[", index))
        ):
            end = text.find("\n", index)
            advance(len(text) if end < 0 else end)
            continue
        if lang != "json" and text.startswith("/*", index):
            end = text.find("*/", index + 2)
            if end < 0:
                raise ValueError(f"unterminated comment at line {line}")
            if header:
                for offset, comment_line in enumerate(text[index:end].split("\n")):
                    field = HEADER_FIELD.match(comment_line)
                    if field:
                        tokens += [(line + offset, field.group(1)), (line + offset, ":"), (line + offset, "<value>")]
                header = False
            advance(end + 2)
            continue
        if character in "'\"" or (lang == "js" and character == "`"):
            end = string_end(text, index)
            body = text[index + 1 : end - 1]
            if MARKUP.search(body):
                tokens += tokenize(body, lang, line)
            else:
                tokens.append((line, text[index:end]))
                for piece in interpolations(body, character, lang):
                    tokens += tokenize(piece, lang, line)
            advance(end)
            continue
        match = NUMBER.match(text, index) or NAME.match(text, index)
        if match:
            tokens.append((line, match.group(0)))
            advance(match.end())
            continue
        operator = next((op for op in OPERATORS if text.startswith(op, index)), character)
        tokens.append((line, operator))
        advance(index + len(operator))
    return tokens


def part_lines(tokens: list[Token], start_line: int) -> range:
    """The lines of the declaration that starts on start_line; see "Parts" above."""
    depth = 0
    for line, token in tokens:
        if line < start_line:
            continue
        if token in ("(", "[", "{"):
            depth += 1
        elif token in (")", "]", "}"):
            depth -= 1
            if depth == 0 and token in ("]", "}"):
                return range(start_line, line + 1)
        elif token == ";" and depth == 0:
            return range(start_line, line + 1)
    raise ValueError(f"the declaration on line {start_line} does not end")


@dataclass
class Tally:
    tokens: int = 0
    lines: int = 0

    def add(self, other: "Tally") -> None:
        self.tokens += other.tokens
        self.lines += other.lines

    def as_json(self) -> dict[str, int]:
        return {"tokens": self.tokens, "lines": self.lines}


def tracked(root: str) -> list[str]:
    output = subprocess.run(
        ["git", "ls-files", "-z", "--", root], cwd=ROOT, check=True, capture_output=True
    ).stdout.decode("utf-8")
    return sorted(path[len(root) + 1 :] for path in output.split("\0") if path)


def count_file(side: str, path: str, text: str) -> tuple[dict[str, Tally], Tally]:
    """The tokens and lines of one file, by capability, and those of its import lines."""
    config = SIDES[side]
    tokens = tokenize(text, language(path), header=(path == config["main"]))
    owner: dict[int, str] = {}
    source_lines = text.split("\n")
    for part_path, capability, pattern in PARTS:
        if side != "haxe" or part_path != path:
            continue
        start = next((number for number, value in enumerate(source_lines, 1) if re.search(pattern, value)), None)
        if start is None:
            raise ValueError(f"{config['root']}/{path}: no line matches the part pattern {pattern!r}")
        for line in part_lines(tokens, start):
            if line in owner:
                raise ValueError(f"{config['root']}/{path}: line {line} is in two parts")
            owner[line] = capability
    tallies: dict[str, Tally] = {}
    imports = Tally()
    per_line = Counter(line for line, _ in tokens)
    first_token = {}
    for line, token in tokens:
        first_token.setdefault(line, token)
    for line, count in sorted(per_line.items()):
        tally = tallies.setdefault(owner.get(line, config["files"][path]), Tally())
        tally.tokens += count
        tally.lines += 1
        if first_token[line] in IMPORT_WORDS:
            imports.tokens += count
            imports.lines += 1
    return tallies, imports


def measure() -> dict[str, object]:
    result: dict[str, object] = {"sides": {}}
    for side, config in SIDES.items():
        root = config["root"]
        files = tracked(root)
        listed = set(config["files"])
        excluded = set(EXCLUDED[side])
        missing = sorted((listed | excluded) - set(files))
        unlisted = sorted(set(files) - listed - excluded)
        if missing or unlisted:
            raise SystemExit(f"{root}: listed but not tracked {missing}; tracked but not listed {unlisted}")
        by_file = {}
        totals = {capability: Tally() for capability in CAPABILITIES}
        imports = Tally()
        for path in sorted(listed):
            tallies, file_imports = count_file(side, path, (ROOT / root / path).read_text(encoding="utf-8"))
            by_file[path] = {capability: tally.as_json() for capability, tally in tallies.items()}
            for capability, tally in tallies.items():
                totals[capability].add(tally)
            imports.add(file_imports)
        result["sides"][side] = {
            "root": root,
            "capabilities": {capability: tally.as_json() for capability, tally in totals.items()},
            "imports": imports.as_json(),
            "files": by_file,
            "excluded": EXCLUDED[side],
        }
    return result


def ratio(haxe: int, twin: int) -> str:
    return f"{haxe / twin:.2f}" if twin else "-"


def rows(result: dict[str, object]) -> list[tuple[str, dict[str, int], dict[str, int]]]:
    haxe = result["sides"]["haxe"]["capabilities"]
    twin = result["sides"]["twin"]["capabilities"]

    def total(side: dict[str, dict[str, int]], names: tuple[str, ...]) -> dict[str, int]:
        return {key: sum(side[name][key] for name in names) for key in ("tokens", "lines")}

    code = CAPABILITIES[:-1]
    table = [(TITLES[name], haxe[name], twin[name]) for name in CAPABILITIES]
    table.append(("Code (all but config)", total(haxe, code), total(twin, code)))
    table.append(("Total", total(haxe, CAPABILITIES), total(twin, CAPABILITIES)))
    return table


def print_table(result: dict[str, object], files: bool) -> None:
    header = f"{'Capability':<24}{'Haxe tok':>9}{'Twin tok':>9}{'Ratio':>7}{'Haxe ln':>9}{'Twin ln':>9}{'Ratio':>7}"
    print(header)
    print("-" * len(header))
    for title, haxe, twin in rows(result):
        print(
            f"{title:<24}{haxe['tokens']:>9}{twin['tokens']:>9}{ratio(haxe['tokens'], twin['tokens']):>7}"
            f"{haxe['lines']:>9}{twin['lines']:>9}{ratio(haxe['lines'], twin['lines']):>7}"
        )
    print("Ratio is Haxe / twin; below 1.00 means Haxe needs less.")
    haxe, twin = (result["sides"][side]["imports"] for side in ("haxe", "twin"))
    print(
        f"Import lines, included above: Haxe {haxe['tokens']} tokens on {haxe['lines']} lines, "
        f"twin {twin['tokens']} tokens on {twin['lines']} lines."
    )
    if files:
        for side, data in result["sides"].items():
            print(f"\n{side}: {data['root']}")
            for path, tallies in data["files"].items():
                for capability, tally in tallies.items():
                    print(f"  {path:<44}{capability:<10}{tally['tokens']:>6} tokens{tally['lines']:>5} lines")
            for path, reason in data["excluded"].items():
                print(f"  {path:<44}excluded: {reason}")


def self_test() -> None:
    """The tokenizer rules on small hand-counted inputs."""

    def count(text: str, lang: str, header: bool = False) -> int:
        return len(tokenize(text, lang, header=header))

    cases = (
        # name ( string , name ) ;
        ("add_action( 'init', $callback ); // a comment", "php", False, 7),
        # # comments and /* */ comments do not count; <?php is one token.
        ("<?php\n# note\n/* block */ $a = 1;", "php", False, 5),
        # Header: Plugin Name, :, value, then Version, :, value; @package does not count.
        ("<?php\n/**\n * Plugin Name: Recipe Cards\n * Version: 0.1.0\n * @package X\n */\n", "php", True, 7),
        # Markup in a PHP string: < p class = "x" > % s < / p > = 12.
        ("'<p class=\"x\">%s</p>'", "php", False, 12),
        # The same markup in HXX: < p class = "x" > { x } < / p > = 13.
        ("<p class=\"x\">{x}</p>", "hx", False, 13),
        # Haxe interpolation: the string, then name; ${a + b} adds a + b.
        ("'Hi $name and ${a + b}'", "hx", False, 5),
        # A Haxe double-quoted string does not interpolate.
        ('"Hi $name"', "hx", False, 1),
        # JSX: < Button onClick = { ( ) => go ( ) } > Add 5 minutes < / Button > = 20.
        ("<Button onClick={ () => go() }>Add 5 minutes</Button>", "js", False, 20),
        # JSON: { "a" : [ 1 , true ] } = 9.
        ('{"a": [1, true]}', "json", False, 9),
        # Operators take the longest match: $a ?? $b === $c -> 5 tokens.
        ("$a ?? $b === $c", "php", False, 5),
        # Haxe metadata mark @: counts once: @: wpDefault ( 30 ) = 5.
        ("@:wpDefault(30)", "hx", False, 5),
    )
    for text, lang, header, expected in cases:
        actual = count(text, lang, header)
        if actual != expected:
            raise SystemExit(f"tokenizer self-test: {text!r} ({lang}) gave {actual} tokens, expected {expected}: {tokenize(text, lang, header=header)}")
    # A part ends at the closing brace, not at the first closing parenthesis.
    tokens = tokenize("x;\nfunction f(a) {\n  return a;\n}\ny;", "hx")
    if part_lines(tokens, 2) != range(2, 5):
        raise SystemExit("tokenizer self-test: function part lines differ")
    print(f"count-density self-test passed: {len(cases)} tokenizer cases, 1 part case")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--files", action="store_true", help="also print each file and part")
    parser.add_argument("--json", action="store_true", help="print everything as JSON")
    parser.add_argument("--self-test", action="store_true", help="check the tokenizer on hand-counted inputs")
    arguments = parser.parse_args()
    if arguments.self_test:
        self_test()
        return
    result = measure()
    if arguments.json:
        result["table"] = [
            {"capability": title, "haxe": haxe, "twin": twin} for title, haxe, twin in rows(result)
        ]
        print(json.dumps(result, indent=2, sort_keys=True))
    else:
        print_table(result, arguments.files)


if __name__ == "__main__":
    main()
