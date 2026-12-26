#!/usr/bin/env python3
"""Count the authored code of Recipe Cards in Haxe and in its PHP+JS twin.

The Haxe side is benchmarks/recipe-cards-haxe, the example plugin as it was on
2026-12-25, with the project files of examples/first-vertical. The twin is
benchmarks/recipe-cards-php, written by hand from the example's README and
its WordPress checks of that time. benchmarks/recipe-cards-php-single/recipe-cards.php is
the same PHP in one file, so the twin is counted in two layouts.
benchmarks/README.md says how the twin was written and what the numbers mean.

Usage:
    python3 benchmarks/count-density.py           # the tables
    python3 benchmarks/count-density.py --files   # also each file and part
    python3 benchmarks/count-density.py --scope   # code one side has, the other not
    python3 benchmarks/count-density.py --json    # everything as JSON
    python3 benchmarks/count-density.py --model-tokens   # what a language model reads
    python3 benchmarks/count-density.py --self-test

What counts
-----------
SIDES lists each side's authored files and the capability each belongs to.
Files that declare several capabilities are split by PARTS. Every other
tracked file under a side's root must be in EXCLUDED with a reason: lock
files, files that wphx writes, tests, documentation and ignore files. A
listed file that Git does not track is an error, and so is a tracked file
that is neither listed nor excluded. Build output is ignored by Git, so it is
never seen.

The tokenizer
-------------
One lexical tokenizer counts every language (Haxe, PHP, JavaScript with JSX,
JSON). In code it reads the text from left to right and, at each position,
takes the first of these rules that matches:

1. Whitespace is skipped.
2. Comments are skipped: `//` to the end of the line, `/* ... */`, and in
   PHP also `#` to the end of the line. One exception: in the first comment
   of the main plugin file, each plugin header line that WordPress reads
   (`Plugin Name: Recipe Cards`, `Version: 0.1.0` and the other keys in
   HEADER_KEYS) counts 3 tokens: the key, the colon and the value. (The same
   member in JSON counts 3, or 4 with its comma.) The rest of that comment
   does not count.
3. A string literal ('...', "...", or a JavaScript `...` template) counts as
   one token, with two exceptions:
   - Markup in a string counts as markup. When the text of a string
     contains an HTML tag (`<` followed by a letter or `/`, but not the
     `(?P<name>` or `(?<name>` of a regular expression), that text is
     tokenized as markup (below), so `'<p class="x">%s</p>'` in PHP counts
     about as many tokens as `<p class="x">{x}</p>` in HXX or JSX.
   - Interpolation counts as code. `$name` and `${expression}` in a Haxe
     single-quoted string, `$name` and `{$expression}` in a PHP
     double-quoted string, and `${expression}` in a JavaScript template each
     add the tokens of the name or expression.
4. In Haxe and JavaScript, `<` starts inline markup (HXX or JSX) when a
   letter or `>` follows it and the token before it cannot end a value (for
   example `return`, `(`, `=`, `,`, `?`, `:` or `=>`). After a name or `)`,
   `<` is an operator, as in `a < b` or `EditProps<RecipeAttributes>`.
5. A number counts as one token (`30`, `28.349523125`, `0x1F`).
6. A name counts as one token: a keyword, an identifier, or a PHP
   `$variable`.
7. An operator counts as one token, taking the longest match in OPERATORS,
   for example `<?php`, `=>`, `->`, `::`, `===`, `...` and Haxe's metadata
   mark `@:`.
8. Any other character counts as one token: `(`, `)`, `{`, `}`, `[`, `]`,
   `;`, `,`, `.`, `:`, `<`, `>`, `/`, `=`, `!`, `+` and so on.

Markup is counted the same way in JSX, in HXX and in HTML inside a PHP
string. In a tag, `<`, `/`, `>`, the tag name, each attribute name, `=`, each
quoted value (one token) and the braces of an expression count, and the
expression counts as code. In text between tags, each word, number and
punctuation mark counts once; quotes and `//` in text are text, not strings
or comments. A closing tag closes the open tags inside it, as HXX's
`<if {x}>yes<else>no</if>` needs.

A line counts when at least one token is on it, so blank lines and comment
lines do not count.

Other counting rules
--------------------
The default rule counts a string as one token but each part of a dotted name
(`Hooks.init` is 3, `'init'` is 1), so it does not favor Haxe. RULES gives
the same files under other rules, to show how much the rule moves the ratio:

- characters: the non-whitespace characters of the tokens;
- dotted: a dotted name counts once: `a.b.c` in Haxe and JavaScript, and
  `A::b` and `$a->b` in PHP (where `.` joins strings);
- no-imports: the default rule without import lines, the lines whose first
  token is `import`, `using`, `use` or `require_once`.

Model tokens
------------
--model-tokens counts the same files as a language model reads them, with
o200k_base, a public tokenizer of OpenAI (`python3 -m pip install tiktoken`; its
first use downloads the vocabulary). Other models split text in other ways.
"As written" encodes whole files. "Without comment lines" encodes only the
lines that have a token of the rules above, for each capability apart.

Even split
----------
Each lane's import.hx, and Site.hx's wildcard import of each lane, serve
several capabilities, so they count in "plugin". The tables also show them
divided evenly instead: SHARED names each such file or line and the package
whose modules it serves, and each module takes an equal share for its
capability. The script fails when a SHARED pattern matches nothing, when a
shared line is not in "plugin", or when the package has no module.

Parts
-----
A part starts on the line of the first non-blank character of the first text
that its pattern matches. The pattern is searched in the whole file, so it
may span lines, for example to pick one of several `Rest.get({` entries by
its handler. A
"declaration" part ends on the line where the declaration ends: the first
`;` outside brackets, or the `}` or `]` that closes the brackets it opened.
A "call" part ends on the line of the bracket, of any kind, that closes the
brackets it opened, so `Rest.get({...})` ends at its `)`. A "section" part
ends before the next section of the same file, or at the end of the file.
The lines of a part belong to the part's capability; the other lines of the
file belong to the file's capability. A part may lie inside another part, and
then its lines belong to it; parts that overlap otherwise are an error.
"""

from __future__ import annotations

import argparse
import json
import posixpath
import re
import subprocess
from collections import Counter
from dataclasses import dataclass
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]

CAPABILITIES = ("hooks", "rest", "data", "block", "loaded", "settings", "plugin", "config")
CODE = CAPABILITIES[:-1]
TITLES = {
    "hooks": "Action and filter",
    "rest": "REST routes",
    "data": "WordPress data API",
    "block": "Dynamic block",
    "loaded": "Block with loaded data",
    "settings": "Settings page",
    "plugin": "Plugin declaration",
    "config": "Project config",
}

TWIN_BLOCK = {
    "src/recipe/block.json": "block",
    "src/recipe/index.js": "block",
    "src/recipe/render.php": "block",
    "src/latest-recipes/block.json": "loaded",
    "src/latest-recipes/index.js": "loaded",
    "src/latest-recipes/render.php": "loaded",
}

# Each side's authored files, relative to its root, with their capability.
# "plugin" is code that belongs to no one capability: the plugin declaration
# or header, and code that several capabilities share.
SIDES = {
    "haxe": {
        "title": "Haxe",
        "root": "benchmarks/recipe-cards-haxe",
        "main": None,
        "files": {
            "src/recipe/cards/Site.hx": "plugin",
            "src/recipe/cards/Kitchen.hx": "plugin",
            "src/recipe/cards/CardSettings.hx": "settings",
            "src/recipe/cards/Recipe.hx": "block",
            "src/recipe/cards/editor/RecipeEditor.hx": "block",
            "src/recipe/cards/markup/RecipeCard.hx": "block",
            "src/recipe/cards/markup/SettingsIntro.hx": "settings",
            "src/recipe/cards/LatestRecipes.hx": "loaded",
            "src/recipe/cards/editor/LatestRecipesEditor.hx": "loaded",
            "src/recipe/cards/markup/LatestRecipesList.hx": "loaded",
            # One import.hx per lane holds the imports of every module of its package, which
            # serve several capabilities, so they count as shared code, as "plugin".
            "src/recipe/cards/markup/import.hx": "plugin",
            "src/recipe/cards/editor/import.hx": "plugin",
            # The project files that copy-haxe-project.sh adds.
            "../../examples/first-vertical/wordpress-hx.json": "config",
            "../../examples/first-vertical/package.json": "config",
            "../../examples/first-vertical/.haxerc": "config",
        },
    },
    "twin": {
        "title": "Twin, files",
        "root": "benchmarks/recipe-cards-php",
        "main": "recipe-cards.php",
        "files": {
            "recipe-cards.php": "plugin",
            "includes/hooks.php": "hooks",
            "includes/rest-api.php": "rest",
            "includes/rest-posts.php": "data",
            "includes/block.php": "block",
            "includes/settings.php": "settings",
            "uninstall.php": "settings",
            **TWIN_BLOCK,
            "package.json": "config",
        },
    },
    "single": {
        "title": "Twin, one file",
        "root": "benchmarks/recipe-cards-php-single",
        "main": "recipe-cards.php",
        "files": {
            "recipe-cards.php": "plugin",
            **{f"../recipe-cards-php/{path}": capability for path, capability in TWIN_BLOCK.items()},
            "../recipe-cards-php/uninstall.php": "settings",
            "../recipe-cards-php/package.json": "config",
        },
    },
}
TWINS = ("twin", "single")

# (file, capability, pattern where the part starts, kind); see "Parts".
PARTS = {
    "haxe": (
        ("src/recipe/cards/Site.hx", "hooks", r"^\s*hooks:", "declaration"),
        ("src/recipe/cards/Site.hx", "rest", r"^\s*routes:", "declaration"),
        # The three routes that read WordPress, inside routes:, picked by handler.
        ("src/recipe/cards/Site.hx", "data", r"Rest\.get\([^\n]*\bKitchen\.latest\)", "call"),
        ("src/recipe/cards/Site.hx", "data", r"Rest\.get\([^\n]*\bKitchen\.drafts\)", "call"),
        ("src/recipe/cards/Site.hx", "data", r"Rest\.get\([^\n]*\bKitchen\.post\)", "call"),
        ("src/recipe/cards/Site.hx", "settings", r"^\s*settings:", "declaration"),
        # The block's entry in WordPress.plugin. Site.hx imports the editor and markup packages with
        # one wildcard each, which several capabilities share, so they stay in "plugin".
        ("src/recipe/cards/Site.hx", "block", r"^\s*blocks:", "declaration"),
        # The latest recipes block's entry, inside blocks:, with its loader.
        ("src/recipe/cards/Site.hx", "loaded", r"Blocks\.dynamicBlock\(LatestRecipes,", "call"),
        ("src/recipe/cards/Kitchen.hx", "data", r"^import wordpresshx\.api\.\*;", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "rest", r"^typedef Conversion\b", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "rest", r"^typedef KitchenStatus\b", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "data", r"^typedef LatestPosts\b", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "rest", r"^typedef CardInfo\b", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "hooks", r"\bRECIPE_PREFIX =", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "rest", r"\bGRAMS_PER_OUNCE =", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "settings", r"\bFOOTER_LENGTH =", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "data", r"\bLATEST_COUNT =", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "data", r"\bDRAFT_COUNT =", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "hooks", r"\bstatic var opened\b", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "hooks", r"\bfunction open\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "hooks", r"\bfunction labelRecipe\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "rest", r"\bfunction convert\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "rest", r"\bfunction status\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "data", r"\bfunction latest\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "loaded", r"\bfunction newest\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "data", r"\bfunction drafts\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "data", r"\bfunction post\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "rest", r"\bfunction card\(", "declaration"),
        ("src/recipe/cards/Kitchen.hx", "settings", r"\bfunction cleanFooter\(", "declaration"),
    ),
    "twin": (),
    # The one-file twin keeps each include file's header comment as a section comment.
    "single": (
        ("recipe-cards.php", "hooks", r"^ \* The init action and the the_title filter\.$", "section"),
        ("recipe-cards.php", "rest", r"^ \* REST API routes under recipe-cards/v1\.$", "section"),
        ("recipe-cards.php", "data", r"^ \* REST routes under recipe-cards/v1 that read posts and the site name\.$", "section"),
        ("recipe-cards.php", "block", r"^ \* The Recipe card and Latest recipes blocks\.$", "section"),
        ("recipe-cards.php", "settings", r"^ \* Settings > Recipe Cards:", "section"),
    ),
}

# Tracked files under a side's root that do not count, with the reason.
EXCLUDED = {
    "haxe": {},
    "twin": {
        ".gitignore": "ignore list, not code",
        "package-lock.json": "lock file",
    },
    "single": {},
}

# Haxe import code that "plugin" counts because it serves several capabilities:
# (file, pattern of its one line or None for the whole file, the package whose
# modules it serves). The even-split view divides the tokens of each entry
# evenly among the modules of that package, each module counting for its
# capability in SIDES.
SHARED = (
    ("src/recipe/cards/markup/import.hx", None, "src/recipe/cards/markup/"),
    ("src/recipe/cards/editor/import.hx", None, "src/recipe/cards/editor/"),
    ("src/recipe/cards/Site.hx", r"^import recipe\.cards\.editor\.\*;", "src/recipe/cards/editor/"),
    ("src/recipe/cards/Site.hx", r"^import recipe\.cards\.markup\.\*;", "src/recipe/cards/markup/"),
)

# Code that one side writes and the other does not, for --scope: (group,
# side, file, what, pattern). The tokens of every match of the pattern
# (re.DOTALL) are counted; when the pattern has groups, only the groups.
SCOPE_GROUPS = {
    "generated": "Hand-written in the twin, generated by wphx or done by the SDK on the Haxe side",
    "scope": "Only one side has it",
}
SCOPE = (
    ("generated", "twin", "recipe-cards.php", "ABSPATH guard of the main file", r"defined\( 'ABSPATH' \) \|\| exit;"),
    ("generated", "twin", "includes/settings.php", "current_user_can check in the page callback",
     r"if \( ! current_user_can\( 'manage_options' \) \) \{.*?\}"),
    ("generated", "twin", "src/recipe/block.json", "$schema in block.json", r'"\$schema": "[^"]*",'),
    ("generated", "twin", "includes/rest-posts.php", "post type and status allow-list, read_post check, perm=editable (wordpresshx.api)",
     r"in_array\( \$post->post_type.*?'read_post', \$post->ID \) \)|'perm'\s*=> 'editable',"),
    ("generated", "twin", "includes/rest-posts.php", "post_data, the fields of one post (wordpresshx.api.Post)",
     r"function post_data\( WP_Post \$post \): array \{.*?\n\}"),
    ("generated", "twin", "includes/rest-posts.php", "the 404 WP_Error for a post it may not show (the adapter, for Null<Post>)",
     r"if \( ! \$found \) \{.*?\}"),
    ("scope", "twin", "includes/settings.php", "sanitize_text_field in the footer sanitizer",
     r"(sanitize_text_field\( \(string\)) \$value (\))"),
    ("scope", "twin", "includes/rest-api.php", "'required' => true on grams", r"'required' => true,"),
    ("scope", "twin", "src/recipe/index.js", "edit view: button variant, size flags",
     r'variant="secondary"|__next40pxDefaultSize|__nextHasNoMarginBottom'),
    ("scope", "twin", "src/latest-recipes/index.js", "latest recipes edit view: button variant", r'variant="secondary"'),
    ("scope", "haxe", "src/recipe/cards/Kitchen.hx", "typed route answers Conversion and KitchenStatus",
     r"typedef Conversion.*?\n\}\n.*?typedef KitchenStatus.*?\n\}"),
    ("scope", "haxe", "src/recipe/cards/Kitchen.hx", "typed route answer CardInfo", r"typedef CardInfo.*?\n\}"),
    ("scope", "haxe", "src/recipe/cards/Kitchen.hx", "typed route answer LatestPosts",
     r"typedef LatestPosts.*?\n\}"),
    ("scope", "haxe", "src/recipe/cards/Kitchen.hx", "named constants for the post counts (the twin writes 5 and 2)",
     r"static inline final (?:LATEST|DRAFT)_COUNT = \d+;"),
    ("scope", "haxe", "src/recipe/cards/editor/RecipeEditor.hx", "edit view: CSS class names and a placeholder",
     r'className="[^"]*"|\{className: "[^"]*"\}|placeholder="[^"]*"'),
)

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

# Tokens after which `<` starts inline markup rather than comparing values.
MARKUP_AFTER = {None, "(", ",", "=", "return", "?", ":", "{", "[", "=>", "->", "&&", "||", ";", "}", "!", "??"}
IMPORT_WORDS = ("import", "using", "use", "require_once")
RULES = ("tokens", "characters", "dotted", "no-imports")
RULE_TITLES = {
    "tokens": "Tokens (the rule above)",
    "characters": "Non-whitespace characters",
    "dotted": "Dotted names as one token",
    "no-imports": "Tokens without import lines",
}

WHITESPACE = re.compile(r"\s+")
NUMBER = re.compile(r"0[xX][0-9a-fA-F]+|\d+(?:\.\d+)?(?:[eE][+-]?\d+)?")
NAME = re.compile(r"\$?[A-Za-z_][A-Za-z0-9_]*")
PLAIN_NAME = re.compile(r"\$?[A-Za-z_][A-Za-z0-9_]*\Z")
INTERPOLATED_NAME = re.compile(r"\$[A-Za-z_][A-Za-z0-9_]*")
MARKUP = re.compile(r"(?<!\(\?)(?<!\(\?P)<[A-Za-z/]")
ESCAPED_QUOTE = re.compile(r"\\(['\"\\])")
HEADER_FIELD = re.compile(r"^[\s*]*(" + "|".join(HEADER_KEYS) + r"):\s*(\S.*?)\s*$")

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
        if body.startswith("{$" if lang == "php" else "${", index):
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


class Lexer:
    """The tokenizer; the module docstring gives its rules."""

    def __init__(self, text: str, lang: str, line: int = 1, header: bool = False) -> None:
        self.text = text
        self.lang = lang
        self.index = 0
        self.line = line
        self.header = header
        self.previous: str | None = None
        self.tokens: list[Token] = []

    def advance(self, to: int) -> None:
        self.line += self.text.count("\n", self.index, to)
        self.index = to

    def emit(self, token: str) -> None:
        self.tokens.append((self.line, token))
        self.previous = token
        self.advance(self.index + len(token))

    def at_end(self) -> bool:
        match = WHITESPACE.match(self.text, self.index)
        if match:
            self.advance(match.end())
        return self.index >= len(self.text)

    def word(self) -> None:
        """A number, a name, an operator or one character."""
        match = NUMBER.match(self.text, self.index) or NAME.match(self.text, self.index)
        if match:
            self.emit(match.group(0))
            return
        self.emit(next((op for op in OPERATORS if self.text.startswith(op, self.index)), self.text[self.index]))

    def expression(self) -> None:
        """`{`, the code of a markup expression, and its `}`."""
        self.emit("{")
        self.code(close_brace=True)
        if self.index < len(self.text):
            self.emit("}")

    def code(self, close_brace: bool = False) -> None:
        depth = 0
        text = self.text
        while not self.at_end():
            character = text[self.index]
            if self.lang != "json" and (
                text.startswith("//", self.index)
                or (self.lang == "php" and character == "#" and not text.startswith("#[", self.index))
            ):
                end = text.find("\n", self.index)
                self.advance(len(text) if end < 0 else end)
                continue
            if self.lang != "json" and text.startswith("/*", self.index):
                end = text.find("*/", self.index + 2)
                if end < 0:
                    raise ValueError(f"unterminated comment at line {self.line}")
                if self.header:
                    for offset, comment_line in enumerate(text[self.index : end].split("\n")):
                        field = HEADER_FIELD.match(comment_line)
                        if field:
                            line = self.line + offset
                            self.tokens += [(line, field.group(1)), (line, ":"), (line, field.group(2))]
                    self.header = False
                self.advance(end + 2)
                continue
            if close_brace:
                if character == "{":
                    depth += 1
                elif character == "}":
                    if depth == 0:
                        return
                    depth -= 1
            if character in "'\"" or (self.lang == "js" and character == "`"):
                self.string()
                continue
            if (
                character == "<"
                and self.lang in ("hx", "js")
                and self.previous in MARKUP_AFTER
                and re.match(r"[A-Za-z>]", text[self.index + 1 : self.index + 2])
            ):
                self.element()
                self.previous = ")"
                continue
            self.word()

    def string(self) -> None:
        end = string_end(self.text, self.index)
        quote = self.text[self.index]
        body = self.text[self.index + 1 : end - 1]
        if MARKUP.search(body):
            inner = Lexer(ESCAPED_QUOTE.sub(r"\1", body), self.lang, self.line)
            stack: list[str] = []
            while not inner.at_end():
                inner.children(stack, expressions=False)
            self.tokens += inner.tokens
        else:
            self.tokens.append((self.line, self.text[self.index : end]))
            for piece in interpolations(body, quote, self.lang):
                inner = Lexer(piece, self.lang, self.line)
                inner.code()
                self.tokens += inner.tokens
        self.previous = ")"
        self.advance(end)

    def element(self) -> None:
        """Inline markup, from its first `<` to the end of that element."""
        stack: list[str] = []
        self.tag(stack)
        while stack and not self.at_end():
            self.children(stack, expressions=True)

    def children(self, stack: list[str], expressions: bool) -> None:
        """Text and expressions up to the next tag, then that tag."""
        while not self.at_end():
            character = self.text[self.index]
            if character == "<" and re.match(r"[A-Za-z/>]", self.text[self.index + 1 : self.index + 2]):
                self.tag(stack)
                return
            if character == "{" and expressions:
                self.expression()
                continue
            self.word()

    def tag(self, stack: list[str]) -> None:
        """One tag, `<` to `>`; opening tags are pushed and closing tags pop."""
        self.emit("<")
        closing = self.text.startswith("/", self.index)
        if closing:
            self.emit("/")
        match = NAME.match(self.text, self.index)
        name = match.group(0) if match else ""
        if match:
            self.emit(name)
        self_closing = False
        while not self.at_end():
            character = self.text[self.index]
            if character == ">":
                self.emit(">")
                if closing:
                    while stack and stack.pop() != name:
                        pass
                elif not self_closing:
                    stack.append(name)
                return
            if character == "/":
                self.emit("/")
                self_closing = True
            elif character == "{":
                self.expression()
            elif character in "'\"":
                self.emit(self.text[self.index : string_end(self.text, self.index)])
            else:
                self.word()


def tokenize(text: str, lang: str, first_line: int = 1, header: bool = False) -> list[Token]:
    """The (line, token) pairs of text; the module docstring gives the rules."""
    lexer = Lexer(text, lang, first_line, header)
    lexer.code()
    return lexer.tokens


def apply_rule(tokens: list[Token], lang: str, rule: str) -> list[tuple[int, int]]:
    """(line, weight) for each counted token under a counting rule."""
    if rule == "tokens":
        return [(line, 1) for line, _ in tokens]
    if rule == "characters":
        return [(line, len(WHITESPACE.sub("", token))) for line, token in tokens]
    if rule == "no-imports":
        first: dict[int, str] = {}
        for line, token in tokens:
            first.setdefault(line, token)
        return [(line, 1) for line, token in tokens if first[line] not in IMPORT_WORDS]
    if rule == "dotted":
        joins = ("::", "->") if lang == "php" else (".",) if lang in ("hx", "js") else ()
        weights = []
        index = 0
        while index < len(tokens):
            line, token = tokens[index]
            weights.append((line, 1))
            index += 1
            if PLAIN_NAME.match(token):
                while index + 1 < len(tokens) and tokens[index][1] in joins and PLAIN_NAME.match(tokens[index + 1][1]):
                    index += 2
        return weights
    raise ValueError(f"unknown rule {rule}")


def part_lines(tokens: list[Token], start_line: int, kind: str = "declaration") -> range:
    """The lines of the declaration or call that starts on start_line; see "Parts"."""
    depth = 0
    for line, token in tokens:
        if line < start_line:
            continue
        if token in ("(", "[", "{"):
            depth += 1
        elif token in (")", "]", "}"):
            depth -= 1
            if depth == 0 and (kind == "call" or token in ("]", "}")):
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


def repository_path(side: str, path: str) -> str:
    return posixpath.normpath(f"{SIDES[side]['root']}/{path}")


def check_files(side: str) -> None:
    """Every listed file is tracked, and every tracked file under the root is listed or excluded."""
    root = SIDES[side]["root"]
    listed = {repository_path(side, path) for path in SIDES[side]["files"]}
    excluded = {repository_path(side, path) for path in EXCLUDED[side]}
    output = subprocess.run(
        ["git", "ls-files", "-z", "--", root, *sorted(listed)], cwd=ROOT, check=True, capture_output=True
    ).stdout.decode("utf-8")
    tracked = {path for path in output.split("\0") if path}
    missing = sorted((listed | excluded) - tracked)
    unlisted = sorted(path for path in tracked - listed - excluded if path.startswith(root + "/"))
    if missing or unlisted:
        raise SystemExit(f"{root}: listed but not tracked {missing}; tracked but not listed {unlisted}")


def owners(side: str, path: str, text: str, tokens: list[Token]) -> dict[int, str]:
    """The capability of each line that a part of the file claims."""
    line_count = text.count("\n") + 1
    parts = [part for part in PARTS[side] if part[0] == path]
    starts = {}
    for _, _, pattern, _ in parts:
        match = re.search(pattern, text, re.MULTILINE)
        if match is None:
            raise ValueError(f"{repository_path(side, path)}: nothing matches the part pattern {pattern!r}")
        first = match.start() + len(match.group(0)) - len(match.group(0).lstrip())
        starts[pattern] = text.count("\n", 0, first) + 1
    sections = sorted(starts[pattern] for _, _, pattern, kind in parts if kind == "section")
    claimed = []
    for _, capability, pattern, kind in parts:
        start = starts[pattern]
        if kind == "section":
            following = [value for value in sections if value > start]
            lines = range(start, following[0] if following else line_count + 1)
        else:
            lines = part_lines(tokens, start, kind)
        claimed.append((lines, capability))
    owner: dict[int, str] = {}
    owner_lines: dict[int, range] = {}
    # Longer parts first, so that a part inside another one takes its lines.
    for lines, capability in sorted(claimed, key=lambda item: -len(item[0])):
        for line in lines:
            outer = owner_lines.get(line)
            if outer is not None and not (outer.start <= lines.start and lines.stop <= outer.stop and len(lines) < len(outer)):
                raise ValueError(f"{repository_path(side, path)}: line {line} is in two parts that overlap")
            owner[line] = capability
            owner_lines[line] = lines
    return owner


def count_file(side: str, path: str, rule: str) -> tuple[dict[str, Tally], Tally]:
    """One file's weight and lines by capability, and those of its import lines."""
    config = SIDES[side]
    text = (ROOT / repository_path(side, path)).read_text(encoding="utf-8")
    lang = language(path)
    tokens = tokenize(text, lang, header=(path == config["main"]))
    owner = owners(side, path, text, tokens)
    first: dict[int, str] = {}
    for line, token in tokens:
        first.setdefault(line, token)
    per_line: Counter[int] = Counter()
    for line, weight in apply_rule(tokens, lang, rule):
        per_line[line] += weight
    tallies: dict[str, Tally] = {}
    imports = Tally()
    for line, weight in sorted(per_line.items()):
        tally = tallies.setdefault(owner.get(line, config["files"][path]), Tally())
        tally.tokens += weight
        tally.lines += 1
        if first[line] in IMPORT_WORDS:
            imports.tokens += weight
            imports.lines += 1
    return tallies, imports


def measure(rule: str = "tokens") -> dict[str, object]:
    sides: dict[str, object] = {}
    for side, config in SIDES.items():
        check_files(side)
        by_file = {}
        totals = {capability: Tally() for capability in CAPABILITIES}
        imports = Tally()
        for path in config["files"]:
            tallies, file_imports = count_file(side, path, rule)
            by_file[path] = {capability: tally.as_json() for capability, tally in tallies.items()}
            for capability, tally in tallies.items():
                totals[capability].add(tally)
            imports.add(file_imports)
        code = Tally()
        for capability in CODE:
            code.add(totals[capability])
        total = Tally()
        total.add(code)
        total.add(totals["config"])
        sides[side] = {
            "root": config["root"],
            "capabilities": {capability: tally.as_json() for capability, tally in totals.items()},
            "code": code.as_json(),
            "total": total.as_json(),
            "imports": imports.as_json(),
            "files": by_file,
            "excluded": EXCLUDED[side],
        }
    return {"rule": rule, "sides": sides}


def model_tokens() -> dict[str, dict[str, int]]:
    """The model tokens of each side: code and configuration as written, and each capability without comment lines."""
    try:
        import tiktoken
    except ImportError:
        raise SystemExit("--model-tokens needs tiktoken: python3 -m pip install tiktoken") from None
    encoding = tiktoken.get_encoding("o200k_base")
    counts: dict[str, dict[str, int]] = {}
    for side, config in SIDES.items():
        check_files(side)
        count: Counter[str] = Counter()
        for path, capability in config["files"].items():
            text = (ROOT / repository_path(side, path)).read_text(encoding="utf-8")
            count["written config" if capability == "config" else "written code"] += len(encoding.encode(text))
            tokens = tokenize(text, language(path), header=(path == config["main"]))
            owner = owners(side, path, text, tokens)
            lines = text.split("\n")
            kept: dict[str, list[str]] = {}
            for line in sorted({line for line, _ in tokens}):
                kept.setdefault(owner.get(line, capability), []).append(lines[line - 1])
            for name, code in kept.items():
                count[name] += len(encoding.encode("\n".join(code) + "\n"))
        count["code"] = sum(count[name] for name in CODE)
        counts[side] = dict(count)
    return counts


def even_split(result: dict[str, object]) -> dict[str, float]:
    """The Haxe tokens of each capability with the SHARED imports divided evenly among the modules they serve."""
    files = SIDES["haxe"]["files"]
    split = {name: float(result["sides"]["haxe"]["capabilities"][name]["tokens"]) for name in CAPABILITIES}
    for path, pattern, package in SHARED:
        text = (ROOT / repository_path("haxe", path)).read_text(encoding="utf-8")
        tokens = tokenize(text, language(path))
        lines = {line for line, _ in tokens}
        if pattern is not None:
            match = re.search(pattern, text, re.MULTILINE)
            if match is None:
                raise ValueError(f"{repository_path('haxe', path)}: nothing matches the shared import {pattern!r}")
            lines = {text.count("\n", 0, match.start()) + 1}
        owner = owners("haxe", path, text, tokens)
        if any(owner.get(line, files[path]) != "plugin" for line in lines):
            raise ValueError(f"{repository_path('haxe', path)}: a shared import is not in plugin")
        served = [capability for module, capability in files.items() if module.startswith(package) and posixpath.basename(module) != "import.hx"]
        if not served:
            raise ValueError(f"{package}: a shared import serves no module")
        count = sum(1 for line, _ in tokens if line in lines)
        split["plugin"] -= count
        for capability in served:
            split[capability] += count / len(served)
    return split


def ratio(haxe: int, twin: int) -> float:
    return round(haxe / twin, 2)


def rows(result: dict[str, object], key: str) -> list[tuple[str, list[int]]]:
    """(title, [Haxe, twin files, twin one file]) for each capability, code and total."""
    sides = result["sides"]
    table = [(TITLES[name], [sides[side]["capabilities"][name][key] for side in SIDES]) for name in CAPABILITIES]
    table.append(("Code (all but config)", [sides[side]["code"][key] for side in SIDES]))
    table.append(("Total (with config)", [sides[side]["total"][key] for side in SIDES]))
    return table


def rule_rows(results: dict[str, dict[str, object]]) -> list[dict[str, object]]:
    table = []
    for rule, result in results.items():
        sides = result["sides"]
        row: dict[str, object] = {"rule": rule}
        for twin in TWINS:
            row[f"code-{twin}"] = ratio(sides["haxe"]["code"]["tokens"], sides[twin]["code"]["tokens"])
            row[f"total-{twin}"] = ratio(sides["haxe"]["total"]["tokens"], sides[twin]["total"]["tokens"])
        table.append(row)
    return table


def scope() -> list[dict[str, object]]:
    found = []
    for group, side, path, what, pattern in SCOPE:
        text = (ROOT / repository_path(side, path)).read_text(encoding="utf-8")
        matches = list(re.finditer(pattern, text, re.DOTALL))
        if not matches:
            raise ValueError(f"{repository_path(side, path)}: no code matches {pattern!r}")
        lang = language(path)
        pieces = [piece for match in matches for piece in (match.groups() or (match.group(0),))]
        tokens = sum(len(tokenize(piece, lang)) for piece in pieces)
        found.append({"group": group, "side": side, "file": path, "what": what, "tokens": tokens})
    return found


def print_tables(result: dict[str, object], results: dict[str, dict[str, object]]) -> None:
    for key in ("tokens", "lines"):
        header = f"{key.capitalize():<24}{'Haxe':>7}{'Files':>8}{'Ratio':>7}{'1 file':>8}{'Ratio':>7}"
        print(header)
        print("-" * len(header))
        for title, (haxe, twin, single) in rows(result, key):
            print(f"{title:<24}{haxe:>7}{twin:>8}{ratio(haxe, twin):>7.2f}{single:>8}{ratio(haxe, single):>7.2f}")
        print()
    print("Files: the twin as written. 1 file: the same PHP in one file. Ratio: Haxe / twin.")
    imports = [f"{SIDES[side]['title']} {value['tokens']} tokens on {value['lines']} lines" for side, value in ((side, result["sides"][side]["imports"]) for side in SIDES)]
    print("Import lines, included above: " + ", ".join(imports) + ".\n")
    split = even_split(result)
    sides = result["sides"]
    print("Even split: the shared imports in Plugin declaration (each import.hx, and Site.hx's")
    print("wildcard imports of the lanes) divided evenly among the modules they serve.")
    header = f"{'Tokens':<24}{'Haxe':>7}{'Files':>8}{'Ratio':>7}{'1 file':>8}{'Ratio':>7}"
    print(header)
    print("-" * len(header))
    for name in CODE:
        haxe = sides["haxe"]["capabilities"][name]["tokens"]
        if round(split[name], 6) == haxe:
            continue
        twin, single = (sides[side]["capabilities"][name]["tokens"] for side in TWINS)
        print(f"{TITLES[name]:<24}{split[name]:>7.0f}{twin:>8}{split[name] / twin:>7.2f}{single:>8}{split[name] / single:>7.2f}")
    print()
    header = f"{'Counting rule':<30}{'Code: files':>12}{'1 file':>8}{'Total: files':>14}{'1 file':>8}"
    print(header)
    print("-" * len(header))
    for row in rule_rows(results):
        print(
            f"{RULE_TITLES[row['rule']]:<30}{row['code-twin']:>12.2f}{row['code-single']:>8.2f}"
            f"{row['total-twin']:>14.2f}{row['total-single']:>8.2f}"
        )


def print_model_tokens() -> None:
    counts = model_tokens()
    titles = {"written code": "Code as written", "code": "Code without comment lines"}
    header = f"{'Model tokens (o200k_base)':<28}{'Haxe':>7}{'Files':>8}{'Ratio':>7}{'1 file':>8}{'Ratio':>7}"
    print(header)
    print("-" * len(header))
    for name in ("written code", "code", *CAPABILITIES):
        haxe, twin, single = (counts[side].get(name, 0) for side in SIDES)
        title = titles.get(name) or f"  {TITLES[name]}"
        print(f"{title:<28}{haxe:>7}{twin:>8}{ratio(haxe, twin):>7.2f}{single:>8}{ratio(haxe, single):>7.2f}")


def print_files(result: dict[str, object]) -> None:
    for side, data in result["sides"].items():
        print(f"\n{SIDES[side]['title']}: {data['root']}")
        for path, tallies in data["files"].items():
            for capability, tally in tallies.items():
                print(f"  {path:<46}{capability:<10}{tally['tokens']:>6} tokens{tally['lines']:>5} lines")
        for path, reason in data["excluded"].items():
            print(f"  {path:<46}excluded: {reason}")


def print_scope() -> None:
    items = scope()
    for group, title in SCOPE_GROUPS.items():
        print(f"\n{title} (tokens under the default rule):")
        for item in items:
            if item["group"] == group:
                print(f"  {SIDES[item['side']]['title']:<13}{item['file']:<45}{item['tokens']:>4}  {item['what']}")


def self_test() -> None:
    """The tokenizer rules on small hand-counted inputs."""
    cases = (
        # name ( string , name ) ;
        ("add_action( 'init', $callback ); // a comment", "php", False, 7),
        # # comments and /* */ comments do not count; <?php is one token.
        ("<?php\n# note\n/* block */ $a = 1;", "php", False, 5),
        # Header: Plugin Name, :, value, then Version, :, value; @package does not count.
        ("<?php\n/**\n * Plugin Name: Recipe Cards\n * Version: 0.1.0\n * @package X\n */\n", "php", True, 7),
        # Markup in a PHP string: < p class = "x" > % s < / p > = 12.
        ("'<p class=\"x\">%s</p>'", "php", False, 12),
        # The same markup in HXX: return < p class = "x" > { x } < / p > = 14.
        ("return <p class=\"x\">{x}</p>", "hx", False, 14),
        # A regular expression's named group is not markup: one string.
        (r"'/convert/(?P<grams>\d+)'", "php", False, 1),
        (r'"/convert/(?P<grams>\\d+)"', "hx", False, 1),
        # An apostrophe in markup text is text: < p > Don ' t stop < / p > = 11.
        ("<p>Don't stop</p>", "js", False, 11),
        ("return <p>Don't stop</p>;", "hx", False, 13),
        # ... also in a PHP string, where it is escaped: < p > Don ' t < / p > = 10.
        (r"'<p>Don\'t</p>'", "php", False, 10),
        # // in markup text is text: < p > see http : / / x . org < / p > = 15.
        ("<p>see http://x.org</p>", "js", False, 15),
        # After markup, code resumes: x = < b > a < / b > ; y = 'it' ; = 15.
        ("x = <b>a</b>; y = 'it';", "js", False, 15),
        # </if> closes HXX's <else>: return < b > < if { x } > yes < else > no < / if > < / b > ; 'z' = 25.
        ("return <b><if {x}>yes<else>no</if></b>; 'z'", "hx", False, 25),
        # A comparison and a type parameter are not markup.
        ("a < b", "js", False, 3),
        ("final p:EditProps<RecipeAttributes> = q;", "hx", False, 10),
        # Haxe interpolation: the string, then name; ${a + b} adds a + b.
        ("'Hi $name and ${a + b}'", "hx", False, 5),
        # A Haxe double-quoted string does not interpolate.
        ('"Hi $name"', "hx", False, 1),
        # JSX: x = < Button onClick = { ( ) => go ( ) } > Add 5 minutes < / Button > = 22.
        ("x = <Button onClick={ () => go() }>Add 5 minutes</Button>", "js", False, 22),
        # JSON: { "a" : [ 1 , true ] } = 9.
        ('{"a": [1, true]}', "json", False, 9),
        # Operators take the longest match: $a ?? $b === $c -> 5 tokens.
        ("$a ?? $b === $c", "php", False, 5),
        # Haxe metadata mark @: counts once: @: wpDefault ( 30 ) = 5.
        ("@:wpDefault(30)", "hx", False, 5),
    )
    for text, lang, header, expected in cases:
        actual = tokenize(text, lang, header=header)
        if len(actual) != expected:
            raise SystemExit(f"tokenizer self-test: {text!r} ({lang}) gave {len(actual)} tokens, expected {expected}: {[t for _, t in actual]}")
    rule_cases = (
        # Hooks.init -> 1; import a.b.c; -> 3; PHP 'a' . 'b' stays 3; A::B -> 1.
        ("Hooks.init", "hx", "dotted", 1),
        ("import a.b.c;", "hx", "dotted", 3),
        ("'a' . 'b'", "php", "dotted", 3),
        ("WP_REST_Server::READABLE", "php", "dotted", 1),
        # Characters: 'init' is 6, Hooks.init is 10.
        ("'init'", "php", "characters", 6),
        ("Hooks.init", "hx", "characters", 10),
        # An import line does not count; the next line does.
        ("import a.b;\nx;", "hx", "no-imports", 2),
    )
    for text, lang, rule, expected in rule_cases:
        actual = sum(weight for _, weight in apply_rule(tokenize(text, lang), lang, rule))
        if actual != expected:
            raise SystemExit(f"rule self-test: {text!r} under {rule} gave {actual}, expected {expected}")
    # A part ends at the closing brace, not at the first closing parenthesis.
    if part_lines(tokenize("x;\nfunction f(a) {\n  return a;\n}\ny;", "hx"), 2) != range(2, 5):
        raise SystemExit("tokenizer self-test: function part lines differ")
    # A call part ends at the parenthesis that closes it, before the next entry of a list.
    if part_lines(tokenize("[\nRest.get({\n  a: 1\n}),\nRest.get({b: 2})\n];", "hx"), 2, "call") != range(2, 5):
        raise SystemExit("tokenizer self-test: call part lines differ")
    print(f"count-density self-test passed: {len(cases)} tokenizer cases, {len(rule_cases)} rule cases, 2 part cases")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("--files", action="store_true", help="also print each file and part")
    parser.add_argument("--scope", action="store_true", help="also print code that one side has and the other does not")
    parser.add_argument("--json", action="store_true", help="print everything as JSON")
    parser.add_argument("--model-tokens", action="store_true", help="print the tokens that a language model reads (needs tiktoken)")
    parser.add_argument("--self-test", action="store_true", help="check the tokenizer on hand-counted inputs")
    arguments = parser.parse_args()
    if arguments.self_test:
        self_test()
        return
    if arguments.model_tokens:
        print_model_tokens()
        return
    results = {rule: measure(rule) for rule in RULES}
    result = results["tokens"]
    if arguments.json:
        result["table"] = {
            key: [{"capability": title, "values": dict(zip(SIDES, values))} for title, values in rows(result, key)]
            for key in ("tokens", "lines")
        }
        result["rules"] = rule_rows(results)
        result["evenSplit"] = {name: round(value, 1) for name, value in even_split(result).items()}
        result["scope"] = scope()
        print(json.dumps(result, indent=2, sort_keys=True))
        return
    print_tables(result, results)
    if arguments.files:
        print_files(result)
    if arguments.scope:
        print_scope()


if __name__ == "__main__":
    main()
