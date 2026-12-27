# WordPress PHP profile

This internal profile consumes the generic `compiler/reflaxe.php` IR and emits
WordPress-specific public PHP artifacts. The dependency is one-way:

```text
compiler/reflaxe.php <- compiler/wordpress
```

SDK-022 owns typed plugin headers, deterministic autoload inclusion, and a
stable namespaced bootstrap class. Both the plugin root and
`includes/autoload.php` return before loading any files when WordPress has
not defined `ABSPATH`. This includes plugins with only editor code and
standard and must-use lifecycle plugins. SDK-023 adds a
closed native-adapter plan for actions, filters, REST routes with explicit
permission callbacks, dynamic block render callbacks, and stable PHP exports.
The profile checks callback visibility, static shape, argument and return types,
by-reference parameters, duplicate registrations, and reserved generated names
before emitting PHP.

The compiler package boundary also consumes reflaxe.php's emitted artifact
graph without reaching back into the generic compiler. A focused tracer compiles
ordinary Haxe into collision-safe per-type PHP files, per-file maps, an explicit
`bootstrap.php`, and a content-addressed graph manifest under the exact
`php74-modern-v1` profile. The WordPress-owned packager validates every PHP/map
binding, creates a deterministic `ABSPATH`-guarded plugin ZIP, excludes maps
from the runtime package, and boots the PHP copied out of that ZIP. This proves
the one-way packaging seam only; it does not claim that the tracer application
is a supported WordPress plugin or that broad Haxe semantics are complete.

G1.3 adds the first lifecycle boundary: the Haxe plan names a public static
zero-argument `Void` method, and the profile emits
`register_activation_hook(__FILE__, callable)` in the plugin root after loading
the local autoloader. The root file matters because WordPress associates an
activation callback with the file passed to that function. A missing, private,
non-static, parameterized, or non-`Void` method stops generation. In the fixture,
the generated callback writes a schema-version option; a fresh WordPress request
then proves that the activation ran and its effect persisted.

SDK-051 completes the bounded plugin lifecycle contract. A typed Haxe plan
selects either a standard plugin or a must-use plugin, declares one schema
option, supplies contiguous one-version upgrade steps, and chooses an explicit
uninstall policy. The generated standard plugin registers activation and
deactivation against its root file, runs upgrades during normal loading, and
optionally owns a guarded `uninstall.php`. The generated must-use plugin has no
activation, deactivation, or uninstall hooks; it upgrades during normal loading
and retains its declared data when its files are removed.

Each upgrade step checkpoints the schema option only after that step succeeds.
A failed later step can therefore retry without repeating completed work, and a
stored schema newer than the package fails closed. The lifecycle fixture builds
deterministic final ZIPs for schema versions 1 and 3, installs their extracted
contents through native WordPress paths, and observes activate, deactivate,
reactivate, failed update, retry, uninstall, must-use loading, and manual
must-use removal. The matrix covers WordPress 7.0 with MySQL and MariaDB on PHP
8.4.23, plus the exact locked WordPress 7.0 source mounted on PHP 7.4.33 with
MySQL. It does not claim multisite, deployment rollback, a public release, or
production support.

SDK-025 projects the generic compiler's authenticated UTF-8 byte mappings into
the public WordPressHx range-map and package-index formats. A representative
five-file plugin deliberately fails through an action, REST callback,
dynamic-block renderer, and public-to-private call. The exact same adapter PHP
is exercised in development, packaged-evidence, and PHP-only production
profiles. Line-only native frames map only through unique emitter-owned trace
anchors; no nearest-line or basename lookup is allowed.

Both fixtures are Haxe-only application inputs. Their public artifacts contain
ordinary WordPress functions, callable arrays, native arrays and objects, and
readable stable classes; no application raw-PHP string, stock Haxe runtime, or
HXX runtime enters the output. The adapter fixture is exercised by an ordinary
non-Haxe PHP caller, exact PHP 7.4 and 8.4 containers, and clean WordPress 7.0
MySQL and MariaDB installs. Its runtime proof includes a native action/filter,
REST success and `WP_Error` paths, escaped dynamic-block rendering, reflection,
by-reference mutation, and the root-owned activation hook.

The source-correlation fixture also runs as a genuinely activated plugin on
clean WordPress 7.0 MySQL and MariaDB installs. Its native exception frames are
preserved. A deterministic production ZIP contains the five readable PHP files
and no diagnostic metadata; a separate content-bound debug companion contains
the adapter map and source index but no PHP or Haxe source. The Haxe/Genes CLI
consumer is documented in [`packages/cli`](../../packages/cli/README.md).

The compiler fixtures also pass SDK-026's pinned syntax, formatter, WPCS,
PHP-compatibility, PHPStan, duplicate-symbol, and autoload policy. In the CLI,
the same policy runs inside the complete private staging transaction and emits
an ownership-bound report; applications maintain no PHP tool configuration.
The emitted compiler manifests remain internal evidence records. They do not
claim the ADR-006 semantic-plan schema, the full typed hook/REST/block catalogs,
HXX lowering, publication, or production support. Those surfaces remain
dependency-gated.

Run the local generator, snapshot, fail-closed validation, and native-caller
gate:

```bash
bash compiler/wordpress/scripts/test.sh
bash compiler/wordpress/scripts/test-reflaxe-module-package.sh
bash scripts/php-quality/test-production.sh
```

Then run the exact PHP 7.4/8.4 container matrix and real WordPress 7.0 fixture:

```bash
bash compiler/wordpress/scripts/test-php-matrix.sh
bash compiler/wordpress/scripts/test-wordpress.sh
bash compiler/wordpress/scripts/test-lifecycle-wordpress.sh
```

ADR-005 defines the public/private emission contract. Publication remains
blocked by SDK-002.
