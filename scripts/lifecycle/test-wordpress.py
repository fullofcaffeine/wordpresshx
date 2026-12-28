#!/usr/bin/env python3
"""Check a plugin's activation, deactivation and uninstall in WordPress 7.0.

The wphx entry given as the first argument (packages/cli/build/wphx.js)
scaffolds the plugin lifecycle-probe, replaces its source with
scripts/lifecycle/probe/ and builds it with `wphx build`. Three plans
rewritten by a project macro (PLAN_TAMPERING) must then fail in wphx's plan
reader without changing the published plugin. The probe declares
a settings page of two options (lifecycle_probe_greeting and
lifecycle_probe_loud) and three callbacks: `onActivate` and `onDeactivate`
append what WordPress passed them to the probe's own option
lifecycle_probe_journal, and `onUninstall` deletes that journal and appends
the site it ran on to the network option lifecycle_probe_cleaned.

On a fresh WordPress 7.0/MariaDB site from the repository's pinned images,
with lifecycle-wordpress.php calling WordPress's own plugin functions, the
script then:

1. installs the ZIP as the upload screen does and activates, deactivates,
   activates and deactivates it: each callback runs once per call, with
   networkWide false, the stored greeting, and no output. Between the two,
   it fires activate_<plugin> as the Plugins screen does after a failed
   activation (error_scrape): without the argument the callback runs with
   networkWide false, and with a wrongly typed one it is skipped with a
   report that names the action. While the plugin is active, it deletes a
   second copy of it, from another folder: every value stays, and the
   uninstall callback does not run;
2. deletes the plugin as the Delete link does (delete_plugins): its two
   settings options and the journal are gone on the site, the callback ran
   once, and an option of a plugin whose slug extends this one's
   (lifecycle_probe_pro_key) and the site title are kept;
3. installs it again and deletes it on a site whose charset is not UTF-8,
   where its Haxe runtime cannot start: the settings options are deleted all
   the same, the callback does not run, and PHP's error log has the two
   WPHX5207 lines below;
4. turns the site into a subdirectory multisite network of three sites,
   installs the plugin, activates it for the network (networkWide true, once,
   on the main site only) and deactivates it. With the plugin active on site
   2 only, it deletes a second copy: sites 1 and 3 are cleaned, and site 2
   keeps its values. Then it deletes the plugin: the settings options of
   every site are gone, the callback ran on sites 1, 2 and 3 in that order,
   and the other plugin's option and each site title are kept.

Every expected value is written by hand from the probe's source and
WordPress 7.0 behavior: activate_plugin() fires
do_action( "activate_{$plugin}", $network_wide ), deactivate_plugins() fires
do_action( "deactivate_{$plugin}", $network_deactivating ), and
uninstall_plugin() includes the plugin's uninstall.php once, from the main
site.
"""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
import time
from importlib import import_module
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/scaffold"))
sys.path.insert(0, str(ROOT / "scripts/examples"))

plugin_production = import_module("test-plugin-production")
plugin_settings = import_module("test-plugin-settings")
first_vertical = import_module("test-first-vertical")

SLUG = "lifecycle-probe"
PLUGIN = f"{SLUG}/{SLUG}.php"
# A second copy of the plugin, as an upload of a ZIP whose folder has another name leaves it.
COPY = f"{SLUG}-1/{SLUG}.php"
HELPER = "/opt/wordpresshx/lifecycle-wordpress.php"
OPTIONS = ("lifecycle_probe_greeting", "lifecycle_probe_loud")
JOURNAL = "lifecycle_probe_journal"
CLEANED = "lifecycle_probe_cleaned"
# An option of a plugin whose slug, lifecycle-probe-pro, extends the probe's:
# it starts with the probe's option prefix, lifecycle_probe_, but the probe
# does not own it.
DECOY = ("lifecycle_probe_pro_key", "pro-key")
WATCHED = (*OPTIONS, JOURNAL, DECOY[0])
# The site title that docker/wordpress/install.php gives wp_install, and the
# titles the helper's `sites` command gives the network's other sites.
TITLES = {"1": "WordPressHx SDK Harness", "2": "two", "3": "three"}
# The probe's name is its slug in words; the runtime check of the private
# runtime and the generated uninstall.php write these lines.
NOT_UTF8 = "WPHX5207 Lifecycle Probe (lifecycle-probe) cannot run: it needs UTF-8 as the site encoding (the blog_charset option)."
SKIPPED = (
    "WPHX5207 Lifecycle Probe (lifecycle-probe) did not run its uninstall callback lifecycle.probe.Probe.cleanup: "
    "its Haxe runtime cannot start on this site. Its settings options are deleted all the same."
)
# The generated adapter's _doing_it_wrong() message for a wrongly typed activation argument.
MISTYPED = (
    "Lifecycle Probe (lifecycle-probe): activate_lifecycle-probe/lifecycle-probe.php passed arguments that do not "
    "match (bool $networkWide); activate was skipped."
)
ACTIVE = {"active": True, "activeForNetwork": False, "error": None, "outputBytes": 0}
INACTIVE = {"active": False, "activeForNetwork": False, "error": None, "outputBytes": 0}
REMOVED = {"deleted": True, "directoryExists": False, "log": [], "outputBytes": 0}

require = first_vertical.require


# (text in the SDK-written plan, replacement, expected WPHX3301 message). A
# project macro can rewrite the plan after Haxe typing succeeded; the plan
# reader must refuse each rewrite before any PHP is emitted. The plan codec
# writes each object's fields in name order.
PLAN_TAMPERING = (
    (
        '"name":"networkWide","type":"Bool"',
        '"name":"networkWide","type":"Int"',
        "plugin activation callback lifecycle.probe.Probe.activate takes an argument other than the one Bool that WordPress passes",
    ),
    (
        '"methodName":"cleanup","parameters":[]',
        '"methodName":"cleanup","parameters":[{"name":"networkWide","type":"Bool"}]',
        "plugin uninstall callback lifecycle.probe.Probe.cleanup takes parameters, but uninstall.php passes nothing",
    ),
    # uninstall.php deletes the settings options of the plan: a plan that names
    # an option of WordPress itself is refused before anything is emitted.
    (
        '"name":"lifecycle_probe_greeting"',
        '"name":"blogname"',
        "plugin setting name must be a lowercase option name that starts with the plugin slug",
    ),
)


def reject_tampered_plans(runtime: plugin_production.Runtime, project: Path) -> int:
    """Each rewritten plan fails in the plan reader with its message, and the published plugin stays as it was."""
    source_path = project / "src/lifecycle/probe/Site.hx"
    tamper_path = project / "src/lifecycle/probe/Tamper.hx"
    original = source_path.read_text()
    published = plugin_settings.tree(project / "build")
    tamper_path.write_text(plugin_settings.TAMPER_MACRO.replace("package greeting.settings;", "package lifecycle.probe;"))
    try:
        for before, after, message in PLAN_TAMPERING:
            call = f"lifecycle.probe.Tamper.install('{before}', '{after}')"
            source_path.write_text(original.replace("final class Site {", f"@:build({call})\nfinal class Site {{"))
            documents = runtime.command(project, "build", expected=5)
            diagnostics = [event["payload"]["diagnostic"] for event in documents if event.get("event") == "diagnostic"]
            require(
                [(item["code"], item["message"]) for item in diagnostics] == [("WPHX3301", message)],
                f"the rewritten plan {before!r} was not refused as expected:\n{json.dumps(documents, indent=1)}",
            )
            require(plugin_settings.tree(project / "build") == published, f"the rewritten plan {before!r} changed the published plugin")
    finally:
        tamper_path.unlink()
        source_path.write_text(original)
    return len(PLAN_TAMPERING)


def build(cli: Path, scratch: Path) -> Path:
    """Scaffold the probe, give it the probe's source, build it, and return its ZIP."""
    runtime = plugin_production.Runtime(cli.parent, plugin_production.exact_environment(), cli.name)
    runtime.scaffold(["new", "plugin", SLUG, "--project", str(scratch)])
    project = scratch / SLUG
    source = project / "src/lifecycle/probe"
    for path in sorted((ROOT / "scripts/lifecycle/probe").glob("*.hx")):
        shutil.copyfile(path, source / path.name)
    documents = runtime.command(project, "build")
    require(any(value.get("event") == "build-published" for value in documents), f"the probe did not build: {documents!r}")
    plugin = project / "build/wordpress" / SLUG
    for name in ("uninstall.php", "includes/runtime.php", "includes/autoload.php"):
        require((plugin / name).is_file(), f"the probe has no {name}")
    root = (plugin / f"{SLUG}.php").read_text()
    for registration in (
        "register_activation_hook( __FILE__, array( \\Lifecycle\\Probe\\PrivateBridge::class, 'activate' ) );",
        "register_deactivation_hook( __FILE__, array( \\Lifecycle\\Probe\\PrivateBridge::class, 'deactivate' ) );",
    ):
        require(registration in root, f"the main file lacks {registration}")
    reject_tampered_plans(runtime, project)
    return project / "dist" / f"{SLUG}.zip"


class LifecycleSite(first_vertical.Site):
    """The first-vertical check's WordPress site, under its own Compose project."""

    def __init__(self) -> None:
        super().__init__()
        self.project = self.project.replace("first-vertical", "lifecycle")
        self.compose[self.compose.index("--project-name") + 1] = self.project

    def helper(self, *arguments: str, user: str | None = None) -> object:
        return self.php(HELPER, *arguments, user=user)[1]

    def install(self, package: Path) -> None:
        self.copy(package, f"/tmp/{SLUG}.zip")
        self.run("exec", "--no-TTY", "--user", "root", first_vertical.SERVICE, "chown", "www-data", f"/tmp/{SLUG}.zip")
        _, installed = self.php("/opt/wordpresshx/plugin-zip-wordpress.php", "install", f"/tmp/{SLUG}.zip", "ziparchive", user="www-data", prints_html=True)
        require(installed["result"] is True and installed["plugin"] == PLUGIN, f"the probe did not install: {installed!r}")

    def delete_copy(self) -> None:
        plugins = "/var/www/html/wp-content/plugins"
        self.run("exec", "--no-TTY", "--user", "www-data", first_vertical.SERVICE, "cp", "-R", f"{plugins}/{SLUG}", f"{plugins}/{SLUG}-1")
        removed = self.helper("remove", COPY, user="www-data")
        require(removed == REMOVED, f"deleting a second copy of the probe differed: {removed!r}")

    def state(self) -> object:
        return self.helper("state", *WATCHED, "blogname")


def options(greeting: str | None, loud: str | None, journal: str | None, title: str) -> dict[str, object]:
    return {OPTIONS[0]: greeting, OPTIONS[1]: loud, JOURNAL: journal, DECOY[0]: DECOY[1], "blogname": title}


def single_site(site: LifecycleSite, package: Path) -> list[str]:
    site.install(package)
    require(site.helper("seed", *DECOY) == {"seeded": [1]}, "seeding the other plugin's option failed")
    require(site.helper("activate", PLUGIN, "0") == ACTIVE, "first activation differed")
    require(site.helper("deactivate", PLUGIN, "0") == INACTIVE, "first deactivation differed")
    # After a failed activation the Plugins screen fires activate_<plugin>
    # without its argument to show the failure: the callback runs with
    # networkWide false. A wrongly typed argument skips it with a report
    # that names the action.
    scraped = site.helper("scrape", PLUGIN)
    require(scraped == {"outputBytes": 0, "reports": []}, f"error_scrape differed: {scraped!r}")
    mistyped = site.helper("scrape", PLUGIN, "yes")
    require(mistyped == {"outputBytes": 0, "reports": [MISTYPED]}, f"a mistyped activation argument differed: {mistyped!r}")
    # The activation callback takes the settings: it reads the stored greeting.
    for name, value in ((OPTIONS[0], "Bonjour"), (OPTIONS[1], "1")):
        site.helper("seed", name, value)
    require(site.helper("activate", PLUGIN, "0") == ACTIVE, "second activation differed")
    # Deleting an unused copy keeps what the active plugin stored.
    journal = (
        "activate network=false greeting=Hello;deactivate network=false;activate network=false greeting=Hello;"
        "activate network=false greeting=Bonjour;"
    )
    site.delete_copy()
    state = site.state()
    require(state == {"sites": {"1": options("Bonjour", "1", journal, TITLES["1"])}, "cleaned": None}, f"after deleting a copy: {state!r}")
    require(site.helper("deactivate", PLUGIN, "0") == INACTIVE, "second deactivation differed")
    journal += "deactivate network=false;"
    state = site.state()
    require(state == {"sites": {"1": options("Bonjour", "1", journal, TITLES["1"])}, "cleaned": None}, f"before deletion: {state!r}")

    removed = site.helper("remove", PLUGIN, user="www-data")
    require(removed == REMOVED, f"deleting the probe differed: {removed!r}")
    state = site.state()
    require(state == {"sites": {"1": options(None, None, None, TITLES["1"])}, "cleaned": "site 1;"}, f"after deletion: {state!r}")
    return [
        "activation-and-deactivation-once-each-with-settings",
        "deleting-an-unused-copy-keeps-the-data",
        "delete-removes-settings-and-journal-keeps-others",
    ]


def runtime_cannot_start(site: LifecycleSite, package: Path) -> str:
    site.install(package)
    require(site.helper("activate", PLUGIN, "0") == ACTIVE, "activation before the charset change differed")
    require(site.helper("deactivate", PLUGIN, "0") == INACTIVE, "deactivation before the charset change differed")
    for name, value in ((OPTIONS[0], "Hallo"), (OPTIONS[1], "")):
        site.helper("seed", name, value)
    require(site.helper("charset", "ISO-8859-1") == {"charset": "ISO-8859-1"}, "setting the charset failed")
    removed = site.helper("remove", PLUGIN, user="www-data")
    require(removed == {**REMOVED, "log": [NOT_UTF8, SKIPPED]}, f"deleting the probe without its runtime differed: {removed!r}")
    require(site.helper("charset", "UTF-8") == {"charset": "UTF-8"}, "restoring the charset failed")
    # The settings options are gone; the callback did not run, so the journal stays and nothing new was cleaned.
    journal = "activate network=false greeting=Hello;deactivate network=false;"
    state = site.state()
    require(state == {"sites": {"1": options(None, None, journal, TITLES["1"])}, "cleaned": "site 1;"}, f"after deletion without runtime: {state!r}")
    return "runtime-cannot-start-options-deleted-callback-skipped-logged"


def network(site: LifecycleSite, package: Path) -> list[str]:
    require(site.helper("network") == {"network": True}, "creating the network failed")
    sites = site.helper("sites")
    require(sites == {"multisite": True, "sites": [1, 2, 3], "created": [2, 3]}, f"unexpected network: {sites!r}")
    site.helper("forget", JOURNAL, CLEANED)
    site.install(package)
    require(site.helper("seed", *DECOY) == {"seeded": [1, 2, 3]}, "seeding the other plugin's option failed")
    network_active = {**ACTIVE, "activeForNetwork": True}
    require(site.helper("activate", PLUGIN, "1") == network_active, "network activation differed")
    require(site.helper("deactivate", PLUGIN, "1") == INACTIVE, "network deactivation differed")
    for name, value in ((OPTIONS[0], "Hej"), (OPTIONS[1], "1")):
        require(site.helper("seed", name, value) == {"seeded": [1, 2, 3]}, f"seeding {name} failed")
    # Activated for the network, the callback ran once, on the main site.
    journal = "activate network=true greeting=Hello;deactivate network=true;"
    state = site.state()
    expected = {
        "sites": {
            "1": options("Hej", "1", journal, TITLES["1"]),
            "2": options("Hej", "1", None, TITLES["2"]),
            "3": options("Hej", "1", None, TITLES["3"]),
        },
        "cleaned": None,
    }
    require(state == expected, f"network before deletion: {state!r}")

    # Active on site 2 only, the plugin keeps that site's values when an unused copy is deleted.
    require(site.helper("activate", PLUGIN, "0", "2") == ACTIVE, "activation on site 2 differed")
    site.delete_copy()
    state = site.state()
    expected = {
        "sites": {
            "1": options(None, None, None, TITLES["1"]),
            "2": options("Hej", "1", "activate network=false greeting=Hej;", TITLES["2"]),
            "3": options(None, None, None, TITLES["3"]),
        },
        "cleaned": "site 1;site 3;",
    }
    require(state == expected, f"network after deleting a copy: {state!r}")
    require(site.helper("deactivate", PLUGIN, "0", "2") == INACTIVE, "deactivation on site 2 differed")
    site.helper("forget", CLEANED)
    for name, value in ((OPTIONS[0], "Hej"), (OPTIONS[1], "1")):
        require(site.helper("seed", name, value) == {"seeded": [1, 2, 3]}, f"seeding {name} again failed")

    removed = site.helper("remove", PLUGIN, user="www-data")
    require(removed == REMOVED, f"deleting the probe from the network differed: {removed!r}")
    state = site.state()
    expected = {
        "sites": {number: options(None, None, None, title) for number, title in TITLES.items()},
        "cleaned": "site 1;site 2;site 3;",
    }
    require(state == expected, f"network after deletion: {state!r}")
    return [
        "network-activation-once-on-main-site",
        "deleting-an-unused-copy-keeps-the-site-that-uses-the-plugin",
        "delete-cleans-every-site-in-order-keeps-others",
    ]


def run(cli: Path) -> dict[str, object]:
    started = time.monotonic()
    seconds: dict[str, int] = {}

    def lap(phase: str) -> None:
        seconds[phase] = round(time.monotonic() - started) - sum(seconds.values())

    with tempfile.TemporaryDirectory(prefix="wordpresshx-lifecycle-") as raw:
        package = build(cli, Path(raw))
        lap("build")
        site = LifecycleSite()
        try:
            site.start()
            _, install = site.php("/opt/wordpresshx/install.php")
            require(install == {"freshInstall": True, "installed": True, "seed": "sdk-090"}, f"unexpected install: {install!r}")
            for helper in ("scripts/scaffold/plugin-zip-wordpress.php", "scripts/lifecycle/lifecycle-wordpress.php"):
                site.copy(ROOT / helper, "/opt/wordpresshx/" + Path(helper).name)
            lap("wordpressStart")
            single = single_site(site, package)
            unstarted = runtime_cannot_start(site, package)
            lap("singleSite")
            multisite = network(site, package)
            lap("multisite")
        finally:
            site.down()
    return {
        "check": "wordpresshx-plugin-lifecycle-wordpress-v1",
        "singleSite": single,
        "runtimeCannotStart": unstarted,
        "multisite": multisite,
        "seconds": {**seconds, "total": round(time.monotonic() - started)},
        "outcome": "passed",
    }


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("usage: test-wordpress.py <packages/cli/build/wphx.js>")
    print(json.dumps(run(Path(sys.argv[1]).resolve()), sort_keys=True, separators=(",", ":")))


if __name__ == "__main__":
    main()
