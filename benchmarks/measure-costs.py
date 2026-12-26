#!/usr/bin/env python3
"""Measure what the Recipe Cards plugin costs beside its hand-written twin.

    python3 benchmarks/measure-costs.py <haxe.zip> <twin.zip>              # sizes and work per request
    python3 benchmarks/measure-costs.py <haxe.zip> <twin.zip> --sizes-only # no Docker
    python3 benchmarks/measure-costs.py <haxe.zip> <twin.zip> --times 200  # also request times
    python3 benchmarks/measure-costs.py --self-test                        # the limits can fail

benchmarks/measure-costs.sh builds both ZIPs and runs it. <haxe.zip> is the
one that `wphx build` writes for the project of
benchmarks/copy-haxe-project.sh, <twin.zip> the one that
benchmarks/build-twin.sh writes.

Sizes come from the two ZIPs. The rest comes from one WordPress 7.0 site
(docker/wordpress/compose.yml, with WP_DEBUG off and PHP's opcode cache on, as
on a live site) that holds both plugins. The must-use plugin
measure-costs-probe.php makes one of them active for each request, so both
serve the same posts from the same database, and requests can alternate.

Both plugins must first answer every measured page, and every other route in
ROUTES, with the same bytes, but for the differences that `comparable` names;
otherwise the numbers would compare different work, and the script fails.

The counts must be the same in five requests in a row. Then the Haxe build's
numbers must stay within LIMITS. There is no limit on time or memory.

For the times, every round requests each page once from each of four arms, in
random order: no plugin, the Haxe build, the twin, and the twin again. The
two twin arms run the same code, so the difference between them shows what
the machine's noise alone produces.
"""

from __future__ import annotations

import argparse
import difflib
import gzip
import json
import platform
import random
import re
import statistics
import sys
import tempfile
import zipfile
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
SLUG = "recipe-cards"
VARIANTS = ("haxe", "twin")
PLUGINS = "/var/www/html/wp-content/plugins"
LOG = "/tmp/wordpresshx-costs.jsonl"
COUNTED_REQUESTS = 5

# The two blocks on one page. Its title also goes through the plugin's the_title filter.
BLOCKS = (
    '<!-- wp:recipe-cards/recipe {"dish":"Lemon pancakes","minutes":35,"vegetarian":true} /-->'
    '<!-- wp:recipe-cards/latest-recipes /-->'
)
PAGES = {
    "block": "Public page with both blocks",
    "rest": "REST read (`/latest`)",
    "admin": "Settings > Recipe Cards",
    "unrelated": "Public page without the plugin's blocks",
}

# The other routes, which are compared but not measured: who asks, the route, and the status that both must answer.
# start() adds posts/{id} for a published post.
ROUTES = (
    ("visitor", "/recipe-cards/v1/convert/250", 200),
    ("visitor", "/recipe-cards/v1/convert/2147483648", 400),
    ("visitor", "/recipe-cards/v1/convert/abc", 404),
    ("visitor", "/recipe-cards/v1/card", 200),
    ("visitor", "/recipe-cards/v1/kitchen", 401),
    ("visitor", "/recipe-cards/v1/drafts", 401),
    ("admin", "/recipe-cards/v1/kitchen", 200),
    ("admin", "/recipe-cards/v1/drafts", 200),
)

# The numbers of the Haxe build that a site owner pays for, and that may grow
# only on purpose. Each limit is about a tenth above the value of 2026-12-23,
# room for ordinary changes of `wphx`; the plugin itself does not change.
# Raise one in the change that needs
# it, and say there what the growth buys.
LIMITS = {
    "zipBytes": (54_000, "the size of the ZIP that a site owner uploads", "bytes"),
    "editorScriptGzip": (1_810, "the JavaScript that every load of the block editor downloads, gzipped", "bytes"),
    "unrelatedFiles": (13, "PHP files of the plugin that a public page without its blocks loads", "files"),
    "blockFiles": (23, "PHP files of the plugin that a public page with its blocks loads", "files"),
    "extraQueries": (0, "database queries that a page makes beyond the twin's, on the page with the most", "queries"),
}


def limit_failures(measured: dict[str, int], details: dict[str, str]) -> list[str]:
    """One message for each number above its limit, with what makes it up."""
    return [
        f"{name} is {measured[name]} {unit}, over its limit of {limit}: {meaning}. It is made of:\n{details[name]}"
        for name, (limit, meaning, unit) in LIMITS.items()
        if name in measured and measured[name] > limit
    ]


def files_of(package: Path) -> dict[str, bytes]:
    with zipfile.ZipFile(package) as archive:
        return {name.removeprefix(f"{SLUG}/"): archive.read(name) for name in archive.namelist() if not name.endswith("/")}


def is_runtime(name: str) -> bool:
    """A file of the SDK and of Haxe's PHP library, not of the plugin's own Haxe classes.

    private/wordpresshx also holds the compiled Kitchen, CardSettings and
    LatestRecipes, which are the plugin's own code. includes/runtime.php and
    the string runtime of the markup package are support code outside it.
    """
    if name.startswith("private/wordpresshx/"):
        return "/recipe/cards/" not in name
    return name in ("includes/runtime.php", "includes/autoload.php", "includes/Bootstrap.php") or name.startswith("includes/markup/runtime/")


def total(files: dict[str, bytes], *suffixes: str) -> int:
    return sum(len(content) for name, content in files.items() if name.endswith(suffixes))


def gzipped(files: dict[str, bytes], suffix: str) -> int:
    """Each file on its own, as a web server sends it."""
    return sum(len(gzip.compress(content, 9, mtime=0)) for name, content in files.items() if name.endswith(suffix))


def sizes(package: Path) -> dict[str, int]:
    files = files_of(package)
    runtime = {name: content for name, content in files.items() if is_runtime(name)}
    return {
        "ZIP as shipped, bytes": package.stat().st_size,
        "Files in the ZIP": len(files),
        "Installed size, bytes": sum(map(len, files.values())),
        "PHP files": sum(name.endswith(".php") for name in files),
        "PHP, bytes": total(files, ".php"),
        "of it support code, files": sum(name.endswith(".php") for name in runtime),
        "of it support code, bytes": total(runtime, ".php"),
        "JSON, bytes": total(files, ".json"),
        "Editor JavaScript, files": sum(name.endswith(".js") for name in files),
        "Editor JavaScript, bytes": total(files, ".js"),
        "Editor JavaScript, gzip bytes": gzipped(files, ".js"),
        "CSS, bytes": total(files, ".css"),
    }


def table(header: list[str], rows: list[list[object]]) -> str:
    def cell(value: object) -> str:
        return f"{value:,}" if isinstance(value, int) else str(value)

    lines = ["| " + " | ".join(header) + " |", "| --- |" + " ---: |" * (len(header) - 1)]
    return "\n".join(lines + ["| " + " | ".join(map(cell, row)) + " |" for row in rows])


def comparable(body: str) -> str:
    """A page without what may differ between two requests: the plugin folder's name, which the probe sets, and the clock
    that an admin page prints for its scripts."""
    body = re.sub(r"/plugins/(haxe|twin)/", "/plugins/recipe-cards/", body)
    return re.sub(r'(var userSettings = \{[^}]*"time":")\d+', r"\1", body)


class Measurement:
    """Both plugins in one WordPress 7.0 site."""

    def __init__(self, first_vertical, packages: dict[str, Path], scratch: Path) -> None:
        self.first_vertical = first_vertical
        self.site = first_vertical.Site()
        # docker/wordpress/compose.yml turns WP_DEBUG on; a live site has it off.
        override = scratch / "compose.costs.yml"
        override.write_text('services:\n  wordpress-mariadb:\n    environment:\n      WORDPRESS_DEBUG: ""\n', encoding="utf-8")
        profile = self.site.compose.index("--profile")
        self.site.compose[profile:profile] = ["--file", str(override)]
        self.packages = packages
        self.scratch = scratch

    def start(self) -> None:
        self.first_vertical.prepare_site(self.site)
        for variant, package in self.packages.items():
            with zipfile.ZipFile(package) as archive:
                archive.extractall(self.scratch / variant)
            self.site.copy(self.scratch / variant / SLUG, f"{PLUGINS}/{variant}")
        self.site.run("exec", "--no-TTY", self.first_vertical.SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
        self.site.copy(ROOT / "benchmarks/measure-costs-probe.php", "/var/www/html/wp-content/mu-plugins/measure-costs-probe.php")
        port = self.site.port()
        self.visitor = self.first_vertical.Session(port, self.site.php_version)
        self.admin = self.first_vertical.Session(port, self.site.php_version)
        self.admin.log_in(self.first_vertical.ADMIN)
        for number in range(1, 7):
            self.publish(f"Pancake tip {number}", "<!-- wp:paragraph --><p>Rest the batter.</p><!-- /wp:paragraph -->")
        unrelated = self.publish("Kitchen news", "<!-- wp:paragraph --><p>We are open.</p><!-- /wp:paragraph -->")
        block = self.publish("Recipe: Lemon pancakes", BLOCKS)
        self.targets = {
            "block": (self.visitor, block),
            "rest": (self.visitor, "/?rest_route=/recipe-cards/v1/latest"),
            "admin": (self.admin, self.first_vertical.SETTINGS_PAGE),
            "unrelated": (self.visitor, unrelated),
        }
        self.routes = (*ROUTES, ("visitor", f"/recipe-cards/v1/posts/{unrelated.removeprefix('/?p=')}", 200))

    def publish(self, title: str, content: str) -> str:
        status, post = self.admin.rest("POST", "/wp/v2/posts", {"title": title, "status": "publish", "content": content})
        if status != 201:
            raise SystemExit(f"could not publish {title!r}: {status} {post!r}")
        return f"/?p={post['id']}"

    def get(self, variant: str, page: str, phase: str = "") -> str:
        session, target = self.targets[page]
        session.cookies["costs"] = f"{variant}.{phase}.{page}"
        status, location, body = session.request("GET", target)
        if status != (403 if (variant, page) == ("none", "admin") else 404 if (variant, page) == ("none", "rest") else 200):
            raise SystemExit(f"{variant} {page}: GET {target} answered {status} {location}")
        return body

    def records(self) -> list[dict]:
        """What the probe wrote since the last call."""
        text = self.site.run("exec", "--no-TTY", self.first_vertical.SERVICE, "sh", "-c", f"cat {LOG} && rm -f {LOG}")
        return [json.loads(line) for line in text.splitlines()]

    def check_same_answers(self) -> None:
        for page in PAGES:
            haxe, twin = (comparable(self.get(variant, page)) for variant in VARIANTS)
            if haxe != twin:
                lines = difflib.unified_diff(twin.splitlines(), haxe.splitlines(), "twin", "haxe", n=0, lineterm="")
                raise SystemExit(f"the two plugins do not answer {page} alike, so their costs cannot be compared:\n" + "\n".join(line[:1500] for line in lines))
        for who, route, expected in self.routes:
            session = {"visitor": self.visitor, "admin": self.admin}[who]
            answers = []
            for variant in VARIANTS:
                session.cookies["costs"] = f"{variant}..route"
                answers.append(session.rest("GET", route))
            if answers[0] != answers[1] or answers[0][0] != expected:
                raise SystemExit(f"the two plugins do not both answer {who} GET {route} with {expected} and the same body: haxe {answers[0]!r}, twin {answers[1]!r}")
        if 'class="recipe-card ' not in self.get("haxe", "block") or "latest-recipes__item" not in self.get("haxe", "block"):
            raise SystemExit("the page with the blocks does not show them")

    def front_end_assets(self, variant: str) -> list[str]:
        """The URLs of the plugin's files in the HTML of the two public pages."""
        return sorted({url for page in ("block", "unrelated") for url in re.findall(rf"[^\"'\s]*/plugins/{variant}/[^\"'\s]*", self.get(variant, page))})

    def count(self) -> dict[tuple[str, str], dict]:
        """The work of each page for each variant; "none" is the site without either plugin."""
        arms = [(variant, page) for variant in ("none", *VARIANTS) for page in PAGES if variant != "none" or page in ("block", "unrelated")]
        # The first requests fill the opcode cache and WordPress's own caches.
        for _ in range(3):
            for variant, page in arms:
                self.get(variant, page)
        for _ in range(COUNTED_REQUESTS):
            for variant, page in arms:
                self.get(variant, page, "count")
                self.get(variant, page, "compile")
        found: dict[tuple[str, str], dict] = {}
        records = self.records()
        for arm in arms:
            repeated, compiled = ([record for record in records if (record["variant"], record["page"], record["phase"]) == (*arm, phase)] for phase in ("count", "compile"))
            exact = [{name: value for name, value in record.items() if name not in ("milliseconds", "peakMemory")} for record in repeated]
            if len(exact) != COUNTED_REQUESTS or any(other != exact[0] for other in exact):
                raise SystemExit(f"{arm}: the counts of {len(exact)} equal requests differ:\n" + "\n".join(json.dumps(value) for value in exact))
            if exact[0]["debug"] or not exact[0]["opcache"]:
                raise SystemExit("the site must run with WP_DEBUG off and the opcode cache on")
            found[arm] = {
                **exact[0],
                "peakMemory": statistics.median(record["peakMemory"] for record in repeated),
                "peakMemoryCompiled": statistics.median(record["peakMemory"] for record in compiled),
            }
        return found

    def times(self, rounds: int) -> dict[tuple[str, str], list[float]]:
        """The server's time for each request, in milliseconds, from Apache's start of the request to WordPress's shutdown."""
        arms = (("none", "a"), ("haxe", "a"), ("twin", "a"), ("twin", "b"))
        order = [(variant, copy, page) for variant, copy in arms for page in PAGES if variant != "none" or page in ("block", "unrelated")]
        shuffle = random.Random(95)
        for number in range(rounds + 10):
            shuffle.shuffle(order)
            for variant, copy, page in order:
                self.get(variant, page, f"warm{copy}" if number < 10 else f"time{copy}")
        found: dict[tuple[str, str], list[float]] = {}
        for record in self.records():
            if record["phase"].startswith("time"):
                arm = record["variant"] + (" again" if record["phase"] == "timeb" else "")
                found.setdefault((arm, record["page"]), []).append(record["milliseconds"])
        return found


def interval(left: list[float], right: list[float]) -> tuple[float, float]:
    """A 95% bootstrap interval of the median of `left` minus the median of `right`."""
    source = random.Random(95)
    differences = sorted(
        statistics.median(source.choices(left, k=len(left))) - statistics.median(source.choices(right, k=len(right))) for _ in range(2000)
    )
    return differences[50], differences[1949]


def spread(values: list[float]) -> str:
    low, middle, high = statistics.quantiles(values, n=4)
    return f"{middle:.1f} ({low:.1f} to {high:.1f})"


def work_tables(counts: dict[tuple[str, str], dict]) -> str:
    def row(page: str, label: str, value) -> list[object]:
        return [label, *(value(counts[(variant, page)]) if (variant, page) in counts else "" for variant in ("none", *VARIANTS))]

    parts = []
    for page, title in PAGES.items():
        parts.append(f"{title}:\n\n" + table(["", "No plugin", "Haxe", "Twin"], [
            row(page, "The plugin's PHP files loaded", lambda count: len(count["ownFiles"])),
            row(page, "of them support code", lambda count: sum(map(is_runtime, count["ownFiles"]))),
            row(page, "The plugin's PHP loaded, bytes", lambda count: sum(count["ownFiles"].values())),
            row(page, "The plugin's classes declared", lambda count: count["ownTypes"]),
            row(page, "The plugin's functions declared", lambda count: count["ownFunctions"]),
            row(page, "PHP files loaded in all", lambda count: count["files"]),
            row(page, "Classes declared in all", lambda count: count["types"]),
            row(page, "Functions declared in all", lambda count: count["functions"]),
            row(page, "Hook callbacks registered in all", lambda count: count["hooks"]),
            row(page, "Database queries in all", lambda count: count["queries"]),
            row(page, "Peak memory in all, KiB", lambda count: round(count["peakMemory"] / 1024)),
            row(page, "Peak memory without an opcode cache, KiB", lambda count: round(count["peakMemoryCompiled"] / 1024)),
        ]))
    return "\n\n".join(parts)


def time_table(times: dict[tuple[str, str], list[float]]) -> str:
    rows = []
    for page, title in PAGES.items():
        haxe, twin, again = (times[(arm, page)] for arm in ("haxe", "twin", "twin again"))
        difference, noise = interval(haxe, twin), interval(again, twin)
        rows.append([
            title,
            spread(times[("none", page)]) if ("none", page) in times else "",
            spread(haxe),
            spread(twin),
            f"{difference[0]:+.2f} to {difference[1]:+.2f}",
            f"{noise[0]:+.2f} to {noise[1]:+.2f}",
        ])
    return table(["Server time, ms: median (middle half)", "No plugin", "Haxe", "Twin", "Haxe minus twin, 95%", "Twin minus itself, 95%"], rows)


def listing(files: dict[str, int]) -> str:
    return "\n".join(f"  {size:>7} {name}" for name, size in sorted(files.items(), key=lambda item: (-item[1], item[0])))


def self_test() -> None:
    at_limit = {name: limit for name, (limit, _, _) in LIMITS.items()}
    details = {name: f"  1 {name}.php" for name in LIMITS}
    assert limit_failures(at_limit, details) == []
    for name in LIMITS:
        failures = limit_failures({**at_limit, name: at_limit[name] + 1}, details)
        assert len(failures) == 1 and failures[0].startswith(f"{name} is {at_limit[name] + 1} ") and f"{name}.php" in failures[0], failures
    print("measure-costs self-test passed")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n", 1)[0])
    parser.add_argument("packages", nargs="*", type=Path, metavar="ZIP", help="the wphx build's ZIP, then the twin's")
    parser.add_argument("--sizes-only", action="store_true", help="read the ZIPs only; no WordPress site")
    parser.add_argument("--times", type=int, default=0, metavar="ROUNDS", help="also time this many requests of each page and variant")
    parser.add_argument("--self-test", action="store_true")
    arguments = parser.parse_args()
    if arguments.self_test:
        self_test()
        return
    if len(arguments.packages) != 2:
        parser.error("give the wphx build's ZIP and the twin's ZIP")

    packages = dict(zip(VARIANTS, (path.resolve() for path in arguments.packages)))
    size = {variant: sizes(package) for variant, package in packages.items()}
    haxe_files = {name: len(content) for name, content in files_of(packages["haxe"]).items()}
    print("## Size\n\n" + table(["", "Haxe", "Twin"], [[name, size["haxe"][name], size["twin"][name]] for name in size["haxe"]]), flush=True)
    measured = {"zipBytes": size["haxe"]["ZIP as shipped, bytes"], "editorScriptGzip": size["haxe"]["Editor JavaScript, gzip bytes"]}
    scripts = {name: bytes_ for name, bytes_ in haxe_files.items() if name.endswith(".js")}
    details = {"zipBytes": listing(haxe_files), "editorScriptGzip": listing(scripts)}

    if not arguments.sizes_only:
        sys.path.insert(0, str(ROOT / "scripts/examples"))
        with tempfile.TemporaryDirectory(prefix="wordpresshx-costs-") as scratch:
            measurement = Measurement(import_module("test-first-vertical"), packages, Path(scratch))
            try:
                measurement.start()
                measurement.check_same_answers()
                print("\nBoth plugins answered every measured page alike.", flush=True)
                counts = measurement.count()
                print(f"\n## Work per request (WordPress 7.0, PHP {measurement.site.php_version})\n\n" + work_tables(counts), flush=True)
                assets = measurement.front_end_assets("haxe")
                print(f"\nThe plugin's scripts and styles on public pages: Haxe {len(assets)}, twin {len(measurement.front_end_assets('twin'))}", flush=True)
                for page in ("unrelated", "block"):
                    print(f"\nThe Haxe build's files on: {PAGES[page]}\n" + listing(counts[("haxe", page)]["ownFiles"]), flush=True)
                queries = {page: [counts[(variant, page)]["queries"] for variant in VARIANTS] for page in PAGES}
                measured |= {"extraQueries": max(haxe - twin for haxe, twin in queries.values())} | {f"{page}Files": len(counts[("haxe", page)]["ownFiles"]) for page in ("unrelated", "block")}
                details |= {"extraQueries": "\n".join(f"  {PAGES[page]}: Haxe {haxe}, twin {twin}" for page, (haxe, twin) in queries.items())} | {f"{page}Files": listing(counts[("haxe", page)]["ownFiles"]) for page in ("unrelated", "block")}
                if arguments.times:
                    times = measurement.times(arguments.times)
                    print(f"\n## Request time, {arguments.times} requests each, on {platform.platform()}\n\n" + time_table(times), flush=True)
            finally:
                measurement.site.down()

    failures = limit_failures(measured, details)
    if failures:
        raise SystemExit("Recipe Cards grew past a limit in benchmarks/measure-costs.py (LIMITS):\n\n" + "\n\n".join(failures))
    print("\nWithin the limits: " + ", ".join(f"{name} {value} of {LIMITS[name][0]}" for name, value in measured.items()))


if __name__ == "__main__":
    main()
