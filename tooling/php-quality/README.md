# Generated-PHP quality toolchain

This directory is the exact, build-only SDK-026 tool graph for generated PHP.
Application projects do not own or maintain a Composer manifest, PHPCS ruleset,
PHPStan configuration, WordPress stubs, or invocation script. The Haxe CLI
embeds the policy bytes, verifies the installed copy beside its executable,
stages the complete in-memory plugin privately, and runs this gate before the
ownership transaction can publish anything.

`composer.lock` pins the complete ten-package graph. `toolchain.json` pins
Composer 2.10.2 by artifact SHA-256, PHP 7.4.33 as the syntax floor, PHP 8.4.7
as the primary lane, WordPress stubs 7.0.0, PHPCS 3.13.6, WPCS 3.4.1,
PHPCompatibilityWP 2.1.8, and PHPStan 2.2.5. WPCS 3.4.1 is the exact patched
boundary for GHSA-3pwp-g2mj-5p3v / CVE-2026-45293; the lock also carries its
required PHPCSExtra 1.5.1 and PHPCSUtils 1.2.3. PHPCS 3.13.6 replaces the
vulnerable 3.13.5 release identified by GHSA-hmqg-cxww-wqhq. `install.sh`
verifies the Composer PHAR before installing, validates the lock, audits
advisories, and lints the runner.

WordPress 7.0 loads `wp-includes/compat.php` before plugins on PHP 7.4.
Its `str_starts_with` function is missing from the pinned WordPress stubs.
Haxe uses it in `Std.parseInt`. The private PHPStan check reads that one
signature from `wordpress-compat.stub`. The policy digest includes the
declaration. The plugin ZIP never contains or loads it. Remove the extra
declaration when the pinned stubs supply the function.

The closed policy is:

- every PHP file: syntax lint and duplicate class/function detection;
- public native PHP: formatter stability, WordPress Core/Extra and security
  sniffs, PHP 7.4 compatibility, PHPStan level 6 with exact WordPress 7.0
  stubs, and an autoload probe that asks the loader for every class;
- private stock-Haxe PHP: PHP 7.4 compatibility, PHPStan level 0, an
  authoritative declaration-matching classmap, and a real autoload probe;
- every success: deterministic scalar receipt with exact policy, lock, stub,
  file-count, classmap, and analysis-level identities.

PHPStan runs with an explicit memory limit of 768M for each analysis. Most of
the memory goes to parsing the WordPress stubs (scanned in full) while the
cache does not hold them yet. Measured on PHP 8.4:

- public, the scaffold lane's combined `typed-news` plugin (hooks, routes, a
  block, a settings page): 484 to 506 MB, also on PHP 8.3 with Xdebug, which
  PHPStan restarts without;
- private, the scaffold lane's `notice-board` plugin (a post type and 38
  private files): 517 MB with an empty cache, 548 MB after the public analysis
  in the same cache, 317 MB with a full cache.

The earlier limit of 512M was too low for both.

When PHPStan fails without a finding, because it reached that limit, refused
its configuration, crashed or was stopped, there is no verdict: `run.php` exits
with 7 instead of 6, and the CLI reports `WPHX3402` instead of `WPHX3400`.

`php run.php <stage>` runs PHPStan with the system's temporary directory.
`wphx build` and `wphx dev` call
`php run.php <stage> --cache=<project>/.wphx/runtime/php-quality`. Then the
runner locks that directory, copies the stage into it, and runs the same
PHPStan commands on that copy with their temporary directory in it (named
after the policy digest), so PHPStan's parsed stubs and compiled
configuration stay warm. PHPStan keeps no result cache either way (it is
given files and `--debug`), so the cache holds no verdict. A failing cached
analysis runs once more without the cache, and that verdict counts. While
another run holds the lock, or when the cache path holds `%` or the cache
cannot be written, a run uses no cache. The CLI README describes the cache,
and `scripts/php-quality/test-cache.py` checks that it never changes a
verdict.

`--custom-capabilities=<name>,...` holds the capabilities that the plugin
declares with `Capability.custom`. The runner then checks the public PHP with
a ruleset of this run that includes `phpcs-public.xml` and sets the
`custom_capabilities` property of `WordPress.WP.Capabilities`. The rule stays
on: it still reports any other unknown capability, a role and a user level.

Generated-code exceptions are versioned in `toolchain.json` and implemented by
the three narrow rulesets, except `server-hxx-settings-intro`, which is a
fixed inline annotation that the CLI writes before one generated statement.
The private compiler lane receives no automatic formatting or WordPress style
rules because changing compiler-owned runtime bytes would invalidate its
evidence. It still receives all correctness,
compatibility, symbol, classmap, and autoload checks. The public lane excludes
only stable Haxe-visible naming (including the compiler-derived class names of
a plugin's markup package), generalized printer layout, and fixed
fail-closed loader diagnostics; input, output, SQL, nonce, capability, escaping,
and other security diagnostics remain blocking. The one escaping exception is
the statement of a settings page method that prints the page's server HXX
intro: it echoes a markup class's result, which server HXX already escaped,
so the CLI writes a fixed `phpcs:ignore` for
`WordPress.Security.EscapeOutput.OutputNotEscaped` on the line before it
(`server-hxx-settings-intro` in `toolchain.json`).

Install and exercise the policy from the repository root:

```bash
bash scripts/php-quality/install.sh
bash scripts/php-quality/test-production.sh
```

The production test runs the three native compiler fixtures twice and then
proves fail-closed syntax, formatter, WPCS security, PHPStan, and duplicate
symbol mutations. The scaffold production gate additionally proves Haxe CLI
policy-tamper rejection, no-write `check` and dry-run behavior, public/private
report ownership, private classmap rejection, exact PHP 7.4/8.4 execution, and
clean WordPress 7.0 activation.

`vendor/` and `.cache/` are ephemeral and ignored. No Composer or analyzer
package is included in a generated plugin, deterministic plugin ZIP, or runtime
dependency graph.
