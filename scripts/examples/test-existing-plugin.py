#!/usr/bin/env python3
"""Check examples/existing-plugin: a plugin in PHP and JavaScript that gets a part written in Haxe.

    python3 scripts/examples/test-existing-plugin.py <packages/cli/build/wphx.js>

The expected values are written by hand from the example's own files. The
check, in WordPress 7.0 with MariaDB (docker/wordpress/compose.yml):

1. builds the plugin with the example's package.sh, after `wphx check` and
   `wphx test`: the ZIP holds the hand-written files as they are and, in
   includes/offers/, the files of the plugin that wphx built;
2. installs the plugin as it was before, version 3.3.0 without the Haxe part,
   changes a price, and reads the prices that its shortcode shows;
3. uploads version 3.4.0 over it on WordPress's upload screen, which compares
   the two versions, so it reads the plugin's main file and not that of the
   part inside it: the plugin stays active, and the prices are the same;
4. publishes an offer (a post type written in Haxe): the shortcode, which is
   PHP, shows the reduced price, because Haxe code filters the hook
   `corner_shop_price`; the block, which is Haxe, writes the price as the
   shop does, because it calls the PHP functions; an offer of a product that
   the shop does not sell is not listed; and the offer has its own address,
   although an update runs no activation hook;
5. saves the Haxe part's setting and sees it in the block;
6. in the editor, gives the Haxe block a style that the plugin's JavaScript
   registers, and sees its class on the page (existing-plugin-playwright.mjs);
7. deactivates and deletes the plugin: no option of either part is left;
8. installs and activates 3.4.0 as on a new site: it prints nothing, and an
   offer has its own address.
"""

from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import zipfile
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/examples"))
vertical = import_module("test-first-vertical")
require = vertical.require

EXAMPLE = ROOT / "examples/existing-plugin"
HELPER = "/opt/wordpresshx/existing-plugin-wordpress.php"
PLUGIN = "corner-shop/corner-shop.php"
SETTINGS_PAGE = "/wp-admin/options-general.php?page=corner-shop"


def run(command: list[str], directory: Path, environment: dict[str, str]) -> None:
    result = subprocess.run(command, cwd=directory, env=environment, text=True, stdout=sys.stderr, stderr=sys.stderr, check=False)
    require(result.returncode == 0, f"{' '.join(command)} exited {result.returncode}")


def build(cli: Path, scratch: Path) -> tuple[Path, Path]:
    """The ZIP of the example, and the ZIP of the plugin as it was before the Haxe part."""
    example = scratch / "existing-plugin"
    shutil.copytree(EXAMPLE, example, ignore=shutil.ignore_patterns("offers", "build", "dist", "runtime", "node_modules", "*.zip"))
    commands = scratch / "bin"
    commands.mkdir()
    (commands / "wphx").write_text(f'#!/bin/sh\nexec node "{cli.resolve()}" "$@"\n')
    (commands / "wphx").chmod(0o755)
    environment = {**os.environ, "PATH": f"{commands}{os.pathsep}{os.environ['PATH']}"}
    run(["wphx", "check"], example / "haxe", environment)
    run(["wphx", "test"], example / "haxe", environment)
    run(["bash", "package.sh"], example, environment)

    package = example / "corner-shop.zip"
    with zipfile.ZipFile(package) as archive, zipfile.ZipFile(example / "haxe/dist/corner-shop.zip") as part:
        files = {name: archive.read(name) for name in archive.namelist() if not name.endswith("/")}
        expected = {f"corner-shop/{name}": (EXAMPLE / "corner-shop" / name).read_bytes() for name in ("corner-shop.php", "uninstall.php", "assets/editor.js")}
        expected |= {"corner-shop/includes/offers/" + name.removeprefix("corner-shop/"): part.read(name) for name in part.namelist()}
    require(files == expected, f"the ZIP does not hold the hand-written files and the built part: {sorted(files.keys() ^ expected.keys())}")

    main = (EXAMPLE / PLUGIN).read_text()
    before, _, _ = main.partition("/*\n * The weekly offers, written in Haxe")
    require(before != main and before.count("3.4.0") == 2, "corner-shop.php has no part to leave out")
    older = scratch / "corner-shop-3.3.0.zip"
    with zipfile.ZipFile(older, "w") as archive:
        archive.writestr(PLUGIN, before.replace("3.4.0", "3.3.0"))
        archive.writestr("corner-shop/assets/editor.js", (EXAMPLE / "corner-shop/assets/editor.js").read_bytes())
    return package, older


def block(heading: str, rows: list[str], classes: str = "wp-block-corner-shop-offer-list") -> str:
    """OfferListMarkup.render, in the block's wrapper element."""
    content = "<ul>" + "".join(f"<li>{row}</li>" for row in rows) + "</ul>" if rows else "<p>No offers this week.</p>"
    return f'<section class="{classes}"><h2>{heading}</h2>{content}</section>'


def check(site: vertical.Site, scratch: Path, package: Path, older: Path) -> dict[str, object]:
    vertical.prepare_site(site)
    site.copy(ROOT / "scripts/examples/existing-plugin-wordpress.php", HELPER)
    _, structure = site.php(HELPER, "permalinks", user="www-data")
    require(structure == "/index.php/%postname%/", f"unexpected permalinks: {structure!r}")
    # A site that asks WordPress.org for nothing: an update looks for more updates.
    site.run("exec", "--no-TTY", vertical.SERVICE, "mkdir", "-p", "/var/www/html/wp-content/mu-plugins")
    site.copy(vertical.OFFLINE, "/var/www/html/wp-content/mu-plugins/wordpresshx-offline.php")
    for file in (older, package):
        site.copy(file, f"/opt/wordpresshx/{file.name}")

    def install(file: Path) -> None:
        html, installed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/opt/wordpresshx/{file.name}", "ziparchive", user="www-data", prints_html=True)
        require("<p>Plugin installed successfully.</p>" in html and installed["plugin"] == PLUGIN, f"unexpected install of {file.name}: {installed!r}")
        _, activation = site.php("/opt/wordpresshx/activate-plugin.php", PLUGIN, "Corner\\Shop\\Bootstrap")
        require((activation["active"], activation["error"], activation["outputBytes"]) == (True, None, 0), f"{file.name} did not activate: {activation!r}")

    install(older)
    _, prices = site.php(HELPER, "price", "bread", "500")
    require(prices == {"bread": 500, "cake": 2400}, f"unexpected prices: {prices!r}")

    visitor, admin = (vertical.Session(site.port(), site.php_version) for _ in range(2))
    admin.log_in(vertical.ADMIN)
    status, page = admin.rest(
        "POST",
        "/wp/v2/pages",
        {
            "title": "Our prices",
            "status": "publish",
            "content": "<!-- wp:shortcode -->Bread [shop_price product=\"bread\"], cake [shop_price product=\"cake\"].<!-- /wp:shortcode -->\n\n"
            "<!-- wp:corner-shop/offer-list /-->",
        },
    )
    require(status == 201, f"creating the page: {status} {page!r}")

    def shows(text: str, when: str) -> None:
        body = vertical.public_page(visitor, page["link"]).split("<body", 1)[1]
        # Between HTML elements, white space of the page's source does not count.
        require(text in re.sub(r">\s+<", "><", body), f"{when}, the page does not show {text!r}:\n{body[:6000]}")

    shows("Bread 5.00 EUR, cake 24.00 EUR.", "with version 3.3.0")

    vertical.replace_plugin(
        site,
        admin,
        package,
        '<td class="name-label">Version</td><td>3.3.0</td><td>3.4.0</td>',
        "You are updating a plugin.",
        "Plugin updated successfully.",
        "corner-shop",
    )
    shows("Bread 5.00 EUR, cake 24.00 EUR.", "after the update")
    shows(block("This week", []), "after the update")

    def publish(title: str, product: str, percent: int, slug: str) -> None:
        meta = {"_corner_shop_product": product, "_corner_shop_percent": percent}
        status, offer = admin.rest("POST", "/wp/v2/corner_shop_offer", {"title": title, "status": "publish", "meta": meta})
        require(status == 201, f"creating the offer {title}: {status} {offer!r}")
        require(offer["link"].endswith(f"/index.php/offers/{slug}/"), f"unexpected address {offer['link']!r}")
        require(title in vertical.public_page(visitor, offer["link"]), f"the page of the offer {title} does not show its title")

    publish("Rye day", "bread", 10, "rye-day")
    publish("Nothing to sell", "tea", 50, "nothing-to-sell")
    publish("Party cake", "cake", 95, "party-cake")
    # 500 cents less 10 percent; 2400 cents less 90 percent, the most that Offers.sensiblePercent keeps.
    rows = ["Party cake: 2.40 EUR", "Rye day: 4.50 EUR"]
    shows("Bread 4.50 EUR, cake 2.40 EUR.", "with the offers")
    shows(block("This week", rows), "with the offers")

    status, _, content = admin.request("GET", SETTINGS_PAGE)
    require(status == 200 and "Heading of the offers" in content, f"the settings page returned {status}")
    status, location, _ = admin.request(
        "POST",
        "/wp-admin/options.php",
        [
            ("option_page", "corner-shop"),
            ("action", "update"),
            ("_wpnonce", vertical.nonce(content)),
            ("_wp_http_referer", SETTINGS_PAGE),
            ("corner_shop_heading", "Until Saturday"),
        ],
    )
    require(status == 302 and "settings-updated=true" in location, f"saving the heading: {status} {location!r}")
    shows(block("Until Saturday", rows), "with the new heading")

    editor = vertical.run_playwright(site, scratch, "existing-plugin-playwright.mjs", "playwright", [str(page["id"])])
    shows(block("Until Saturday", rows, "is-style-corner-shop-chalk wp-block-corner-shop-offer-list"), "with the shop's block style")

    _, stored = site.php(HELPER, "stored")
    require(stored == {"options": ["corner_shop_heading", "corner_shop_prices", "corner_shop_version"], "offerAddresses": True}, f"unexpected options: {stored!r}")
    _, removed = site.php("/opt/wordpresshx/plugin-zip-wordpress.php", "remove", PLUGIN, user="www-data")
    require(removed["deleted"] is True and removed["directoryExists"] is False and removed["error"] is None, f"the plugin was not deleted: {removed!r}")
    _, stored = site.php(HELPER, "stored")
    require(stored == {"options": [], "offerAddresses": False}, f"the deleted plugin left {stored!r}")

    install(package)
    publish("Fresh start", "bread", 20, "fresh-start")
    # 450 cents, the shop's own first price, less 20 percent.
    shows("Bread 3.60 EUR", "after a new install")
    return {"check": "wordpresshx-existing-plugin-v1", "editor": editor, "outcome": "passed"}


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-existing-plugin.py <packages/cli/build/wphx.js>")
    with tempfile.TemporaryDirectory(prefix="wordpresshx-existing-plugin-") as raw:
        scratch = Path(raw).resolve()
        package, older = build(Path(sys.argv[1]), scratch)
        site = vertical.Site()
        try:
            result = check(site, scratch, package, older)
        finally:
            site.down()
    print(json.dumps(result, sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
