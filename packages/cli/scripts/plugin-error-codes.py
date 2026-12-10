#!/usr/bin/env python3
"""Check the stable codes of the project API's compile-time errors, and the README table made from them.

project-api/wordpresshx/_internal/PluginErrors.hx lists every compile-time
error that the project API reports, each with a WPHX7nnn code, a summary and
a fix. The Haxe interpreter runs test/project-api/codes/PrintErrorCodes.hx,
which prints that list, and this script checks that:

- each code is WPHX7000 to WPHX7999 and unique, and the codes ascend in the
  order of the list;
- no code is both in use and retired, and no retired code repeats;
- each summary and fix is one sentence without its final period (the message
  adds it), without a tab, a line break or " Fix: ", and, outside backticks,
  without the internal words of `jargon` (test-project-api.py applies the
  same rule to every expected message that has a code);
- each entry is reported from at least one place in project-api
  (`PluginErrors.<Name>` outside the list), and no place names an entry that
  the list does not have;
- the table in packages/cli/README.md between its two markers is the table
  made from the list, with an anchor for each code and the retired codes.

    python3 packages/cli/scripts/plugin-error-codes.py           # check
    python3 packages/cli/scripts/plugin-error-codes.py --write   # rewrite the README table

packages/cli/scripts/test-project-api.py runs the check.
"""

from __future__ import annotations

import re
import subprocess
import sys
from pathlib import Path

PACKAGE = Path(__file__).resolve().parents[1]
API = PACKAGE / "project-api"
REGISTRY = API / "wordpresshx/_internal/PluginErrors.hx"
README = PACKAGE / "README.md"
BEGIN = "<!-- BEGIN plugin-error-codes: written by packages/cli/scripts/plugin-error-codes.py --write -->"
END = "<!-- END plugin-error-codes -->"
CODE = re.compile(r"^WPHX7[0-9]{3}$")
ENTRY = re.compile(r'public static final ([A-Za-z0-9_]+) = entry[0-2]\("(WPHX[0-9]{4})"')
REFERENCE = re.compile(r"\bPluginErrors\.([A-Za-z_][A-Za-z0-9_]*)\b")
# Words that name WordPressHx internals rather than what an author wrote or WordPress does.
JARGON = re.compile(
    r"\b(?:profiles?|planned|lanes?|wp70\S*|stubs?|adapters?|plugin plan|server HXX|Haxe interpreter|as wphx compiles it|this compile)\b",
    re.IGNORECASE,
)
# The plugin plan is the one internal name an author meets, when it differs from the source; the README explains it.
ALLOWED = {"WPHX7005": {"plugin plan"}}
CODED = re.compile(r"^(WPHX[0-9]{4}): ")


def jargon(code: str, text: str) -> str | None:
    """The first internal word of `text` outside backticks, except a word allowed for `code`; None when there is none."""
    plain = re.sub(r"`[^`]*`", "", text)
    for match in JARGON.finditer(plain):
        if match.group(0).lower() not in ALLOWED.get(code, set()):
            return match.group(0)
    return None


def registry() -> tuple[list[tuple[str, str, str]], list[str]]:
    printed = subprocess.run(
        ["haxe", "-cp", str(API), "-cp", str(PACKAGE / "test/project-api/codes"), "-main", "PrintErrorCodes", "--interp"],
        text=True,
        capture_output=True,
        check=False,
    )
    if printed.returncode != 0 or printed.stderr:
        raise SystemExit(f"PrintErrorCodes failed:\n{printed.stdout}{printed.stderr}")
    entries = []
    retired = []
    for line in printed.stdout.splitlines():
        parts = line.split("\t")
        if len(parts) == 2 and parts[0] == "retired":
            retired.append(parts[1])
        elif len(parts) == 3:
            entries.append((parts[0], parts[1], parts[2]))
        else:
            raise SystemExit(f"PrintErrorCodes printed a line without a code, a summary and a fix: {line!r}")
    return entries, retired


def problems_of(entries: list[tuple[str, str, str]], retired: list[str]) -> list[str]:
    problems = []
    codes = [code for code, _, _ in entries]
    for code in retired:
        if not CODE.match(code) or code in codes or retired.count(code) > 1:
            problems.append(f"the retired code {code} is not a WPHX7nnn code, is still in use, or is retired twice")
    for code, summary, fix in entries:
        if not CODE.match(code):
            problems.append(f"{code} is not a code from WPHX7000 to WPHX7999")
        for label, text in (("summary", summary), ("fix", fix)):
            if not text or text != text.strip() or text.endswith("."):
                problems.append(f"{code}: the {label} must be a sentence without its final period: {text!r}")
            if " Fix: " in text or "\n" in text or "\t" in text:
                problems.append(f"{code}: the {label} holds a line break, a tab or ' Fix: ': {text!r}")
            word = jargon(code, text)
            if word is not None:
                problems.append(f"{code}: the {label} uses the internal word {word!r}: {text!r}")
    duplicates = sorted({code for code in codes if codes.count(code) > 1})
    if duplicates:
        problems.append(f"codes used by more than one entry: {duplicates}")
    if codes != sorted(codes):
        problems.append("the codes do not ascend in the order of PluginErrors")
    # Each entry is reported from at least one place.
    declared = ENTRY.findall(REGISTRY.read_text(encoding="utf-8"))
    if [code for _, code in declared] != codes:
        problems.append("the entries of PluginErrors.hx and what PrintErrorCodes printed differ")
    names = {name for name, _ in declared}
    uses: dict[str, list[str]] = {name: [] for name in names}
    for path in sorted(API.rglob("*.hx")):
        if path == REGISTRY:
            continue
        for number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            for name in REFERENCE.findall(line):
                where = f"{path.relative_to(PACKAGE)}:{number}"
                if name in uses:
                    uses[name].append(where)
                elif name != "all":
                    problems.append(f"{where} names PluginErrors.{name}, which PluginErrors does not have")
    for name, code in declared:
        if not uses[name]:
            problems.append(f"PluginErrors.{name} ({code}) is reported from no place")
    return problems


def table(entries: list[tuple[str, str, str]], retired: list[str]) -> str:
    def cell(text: str) -> str:
        return text.replace("|", "\\|")

    rows = ["| Code | Meaning | Fix |", "| --- | --- | --- |"]
    rows += [f'| <a id="{code.lower()}"></a>`{code}` | {cell(summary)}. | {cell(fix)}. |' for code, summary, fix in entries]
    rows += ["", "Retired codes: " + (", ".join(f"`{code}`" for code in retired) if retired else "none") + "."]
    return "\n".join(rows)


def main() -> None:
    write = sys.argv[1:] == ["--write"]
    if sys.argv[1:] not in ([], ["--write"]):
        raise SystemExit("usage: plugin-error-codes.py [--write]")
    entries, retired = registry()
    problems = problems_of(entries, retired)
    if problems:
        raise SystemExit("PluginErrors breaks its rules:\n- " + "\n- ".join(problems))
    readme = README.read_text(encoding="utf-8")
    if readme.count(BEGIN) != 1 or readme.count(END) != 1 or readme.index(BEGIN) > readme.index(END):
        raise SystemExit(f"packages/cli/README.md must hold the markers {BEGIN} and {END} once each, in that order")
    start = readme.index(BEGIN) + len(BEGIN)
    current = readme[start : readme.index(END)]
    expected = "\n" + table(entries, retired) + "\n"
    if write:
        README.write_text(readme[:start] + expected + readme[readme.index(END) :], encoding="utf-8")
        print(f"wrote the table of {len(entries)} codes into packages/cli/README.md")
    elif current != expected:
        raise SystemExit("packages/cli/README.md's table of codes differs from PluginErrors; run plugin-error-codes.py --write")
    else:
        print(f"PluginErrors: {len(entries)} codes, each reported from at least one place, and the README table matches")


if __name__ == "__main__":
    main()
