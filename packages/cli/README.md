# WordPressHx CLI

`@wordpress-hx/cli` is the version-matched host executable for WordPressHx.
SDK-043 adds the production Haxe command foundation at `wphx`; SDK-025's
private `wphx-sdk` trace launcher remains as a compatibility alias for its
authenticated historical evidence. Both applications are authored in Haxe and
Genes emits their Node ESM executables. There is no handwritten JavaScript
implementation and no dependency on a sibling Genes checkout.

The final project command is compiled from `wordpresshx.cli.WphxMain` with
`profiles/wphx.hxml`; the frozen trace-only entry remains compiled from
`wordpresshx.cli.Main` with `profiles/classic.hxml`. No released user depends
on the prototype spelling.

The package is internal and publication remains blocked. Its exact build closure
is recorded in [`dependency-lock.json`](dependency-lock.json): Haxe 4.3.7,
Lix package 15.12.4 (reported CLI 15.12.2),
Genes 1.38.0 at commit
`122162abefc2035b307508e521348ea4fb36dab7`, hxnodejs 10.0.0, and Node
22.17.0. The SDK-034 browser evidence closure additionally pins esbuild 0.27.2,
playwright-core 1.58.2, and the Playwright image's exact platform children:
browser 145.0.7632.6 on Linux AMD64 and 145.0.7632.0 on Linux ARM64. Both
platforms produce byte-identical deliberate-failure stacks and source
correlations. The test harness authenticates and invokes the Haxe shim adjacent to
the active Lix executable, so scoped libraries do not depend on whichever
system Haxe happens to appear first on `PATH`. SDK-025 required no Genes source
change or pull request.

## Generated artifact ownership

SDK-041 adds the production Haxe implementation of
`wordpress-hx.ownership-transaction.v1` under
`wordpresshx.cli.ownership`. Emitters hand it a canonical next manifest and a
complete caller stage. The owner reruns the exact manifest validator callbacks,
rehashes every binary file, copies the complete tree below a private
same-filesystem transaction root, creates an exclusive lock and durable
self-digested journal, moves exact old bytes to backups, and publishes the new
manifest last as the commit marker.

`clean` removes only current manifest entries whose bytes still match.
`adoptGenerated` keeps exact live bytes while transactionally relinquishing the
named entries. Recovery either finalizes a complete committed generation or
walks operations backward and restores exact prior hashes; unexpected live,
backup, lock, journal, or manifest bytes stop recovery without a force path.

This is the safety primitive used by `wphx build`, `wphx clean`, and the
implemented `wphx dev` last-known-good loop. SDK-044 supplies the long-running
watcher, compiler server, typed services, readiness, WordPress reload, and
shutdown engine.

## Project commands

Run commands from a directory at or below a generated `wordpress-hx.json`, or
pass `--project <path>`. The CLI discovers and strictly validates the project,
its self-digested exact lock, profile, package graph, HXML inputs, source and
asset discovery roots, public build environment, and ownership state before it
invokes a tool or writes an artifact.

`wphx new plugin typed-news` creates the first native-producing scaffold. Its
maintained application authority is only:

```haxe
import wordpresshx.WordPress;

final class Site {
    public static final definition = WordPress.plugin();
}
```

Haxe derives the slug, display name, description, text domain, PHP namespace,
WordPress/PHP requirements, version, author, and license from the authenticated
project identity and exact profile. An inline typed options object overrides
only metadata that differs from convention. `check` validates the complete
private generation without writing; `build` atomically publishes three
readable PHP files plus an installable plugin ZIP, `dist/<slug>.zip` (see
[Installable plugin ZIP](#installable-plugin-zip)); and plain `dev` reuses the
same transaction through the managed Haxe compile server, starts a fresh exact
WordPress 7.0/MariaDB development runtime, and installs and activates the
plugin. No additional service declaration or maintained PHP, JavaScript,
WordPress JSON, Compose, or raw target segment is required. `dev
--services=none` is the explicit compile/watch-only opt-out. This pre-release
slice is deliberately limited to the plugin bootstrap; typed hooks and
lifecycle behavior beyond bootstrap remain later work, and the CLI package is
not publicly installable.

```bash
wphx build
wphx build --dry-run --json
wphx check
wphx inspect project
wphx inspect inputs --json
wphx inspect build --json
wphx inspect --why .wphx/generated/effective-inputs.json --json
wphx doctor
wphx clean
```

`inspect --why <generated-path>` is the concise form of
`inspect provenance <generated-path>`. Both resolve one exact current manifest
entry; neither infers ownership from a directory name, filename convention, or
comment.

Git-only hosts can opt in to carrying generated deployment bytes for exact
configured roots. The command never discovers roots from existing files:

```bash
wphx generated-output enable --root wordpress --json
git add .gitignore .wphx/generated-output-vcs.json \
  .github/workflows/wordpresshx-generated-output-*.yml build/wordpress
git commit -m "Review generated deployment output"
./node_modules/.bin/wphx generated-output check --json
```

`enable` requires a clean commit containing the Haxe source, bootstrap, assets,
and exact locks. It performs one ordinary build, writes a self-digested static
policy, changes only a separate bounded `.gitignore` marker, and creates one
project-specific, content-bound GitHub Actions workflow at the repository root.
That workflow installs the exact project dependencies and Node/Haxe versions,
then invokes the same read-only check. `check` requires the policy, marker,
workflow, manifest, and every selected file to be committed; it clones the
local clean HEAD without hard links, removes only the selected roots in that
private clone, regenerates with the running exact CLI, and compares complete
paths, sizes, SHA-256 identities, and bytes. Unselected output roots,
transaction state, `dist`, and release ZIPs remain ignored.
Generated output remains a derived deployment projection: change Haxe, the
generator, or the exact lock and regenerate instead of editing PHP or browser
files by hand. Release packaging continues to regenerate independently.

`build` types the configured Haxe entry directly with the exact locked
toolchain, validates the complete staged generation, and commits it through the
manifest-last artifact owner. `check`, `doctor`, every `inspect` topic, and
`build --dry-run` are read-only. `clean` removes only current manifest entries
whose exact bytes still match and retains every unowned file.

For generated plugins, `check`, dry-run, normal build, and every development
generation infer and execute the same pinned PHP quality policy. The developer
does not add Composer, PHPCS, WPCS, PHPStan, WordPress-stub, or shell
configuration. The Haxe CLI privately stages its exact emission and blocks
publication on syntax, formatter, WordPress correctness/security,
PHP-compatibility, static-analysis, duplicate-symbol, classmap, or autoload
failure. Successful publication includes the canonical owned report at
`build/wordpress/.wphx/php-quality.json`; its policy and file hashes are bound
to the generated-file manifest. Installed policy tampering fails as `WPHX3400`
before live bytes change.

The generic site lane still emits only effective-input metadata, a canonical
reproducibility report, and a deterministic unsigned evidence ZIP; missing
native producers remain explicit skipped stages. The generated plugin lane now
registers its structured PHP producer and emits an ordinary installable plugin
ZIP at `dist/<slug>.zip`. A skipped producer is never represented as a site
build.
`wphx dev` now runs the same complete transaction initially, starts a
project-bound Haxe wait cache when its lease is safe, watches the authenticated
effective-input graph, and serializes coalesced rebuilds. Failed rebuilds keep
the exact last-good manifest live. `wphx dev --services=none` is the explicit
compile/watch-only form. External service trees are owned as one unit: POSIX
uses an SDK sentinel and process group, while Windows uses a packaged native
adapter with a private hidden console that assigns the still-suspended service
to a kill-on-close Job Object before user code starts. Graceful shutdown is
bounded and the forced path never uses `taskkill` or a stored service PID.
The focused hosted Windows corpus passes normal shutdown, forced cleanup of an
ignoring descendant, rapid root replacement, abrupt supervisor loss, port and
secret cleanup, and an unrelated-process control. It calls the production
typed `ServiceSupervisor` and `RunningService` directly; it does not claim the
separately withheld Windows watcher or generated-output durability paths. For a
generated plugin, the already-required
declaration is the complete common path:

```haxe
WordPress.plugin();
```

The CLI derives the typed WordPress defaults from the current compiler
`PluginPlan`, validates the complete published plugin tree against the same
emission, and gives the exact generated plugin tree normal native-runtime
`0755` directory and `0644` file modes after every publication or ownership
no-op. It mounts that tree read-only, mounts the generated development MU
adapter as a private read-only directory, and gives the adapter's secret-free
source the same container-readable modes. Runtime URLs and the reload capability
remain environment-only; private Compose/bootstrap files remain `0600`. The
provider performs a private fresh install and activation and
exposes readiness only after the plugin is active. A generated healthcheck
also gates the installer on the complete pinned-image core, MU-adapter, and
plugin file set, so process creation alone is never treated as distribution
readiness. The ready
event then requires the flushed installer sentinel, HTTP `2xx`, and the exact
active-plugin response header at WordPress's `send_headers` boundary. Timeout
diagnostics report only redacted condition state. Haxe also derives the locked
Compose provider, loopback port, and automatic full-page reload. Failed
generations retain the active last-good bytes and send no reload; the next
complete ownership commit reloads without restarting WordPress.
`Dev.wordpress()` remains the explicit typed service declaration for non-plugin
projects and advanced overrides, while `Dev.service({...})` remains the admitted
no-shell external-service escape hatch. The optional Next.js provider/HMR adapter
and a complete native site producer are not registered.

Use `--json` for canonical JSONL lifecycle events and closed diagnostics. Human
errors include a stable `WPHXnnnn` code, failing stage, safe project-relative
path when one is available, and an actionable remediation. Runtime secrets are
neither read into the effective graph nor serialized into diagnostics.

## Blocks and editor assets

A plugin project declares its block once, in the browser module
`<entry package>.editor.Editor`. `StaticBlock.register` names the attribute
class, the `block.json` metadata, and the typed `edit` and `save` views:

```haxe
package typed.news.editor;

final class Editor {
    public static function main():Void {
        StaticBlock.register(NoteAttributes, {
            name: "typed-news/note",
            title: "Typed note",
            category: BlockCategory.Text,
            edit: Note.edit,
            save: Note.save
        });
    }
}
```

Plain `wphx build` (and `check` and `build --dry-run`) then:

1. types the editor entry with the Gutenberg Genes profile during
   `haxe-typing-and-plan`; Haxe errors in the declaration fail as `WPHX2002`
   at the authored position, and the server typing skips the `editor`
   package;
2. emits `blocks/<slug>/block.json` from the same declaration;
3. bundles the strict TSX with the pinned `@wordpress/scripts` 31.5.0 build in
   `asset-build`, and copies the official `editor.js` and unchanged
   `editor.asset.php` into the block directory after checking that every
   dependency handle is admitted by the `wp70-release` browser catalogs; and
4. registers the block from the plugin's generated PHP:
   `register_block_type( __DIR__ . '/../blocks/<slug>' )` on `init`.

WordPress reads `block.json`, registers `editor.js` as
`<namespace>-<slug>-editor-script` with the dependencies and version from
`editor.asset.php`, and stores the `save` view's markup in posts. No
hand-written JavaScript, `block.json`, asset manifest, or second compile is
involved. Two builds of the same project are byte-identical.

The bundler gets only `PATH`, `TMPDIR`, `NODE_ENV=production`, and private
browserslist and Babel cache settings, so variables such as `BROWSERSLIST` or
`BABEL_ENV`, or a `.browserslistrc` above the temporary directory, cannot change
`editor.js`. A bundle with any other output file, such as a split chunk from a
dynamic import or editor CSS, fails as `WPHX3505` instead of shipping without
it. Block names follow Gutenberg's rule, `^[a-z][a-z0-9-]*/[a-z][a-z0-9-]*$`,
at every layer.

This first slice bundles exactly one static block per plugin; a second
`StaticBlock.register` fails at its own line (`WPX6119`). Stylesheets, view
scripts, dynamic blocks, and other editor surfaces are not wired into
`wphx build` yet. `wphx dev` runs the same editor build in each generation, and
its published-tree check knows the block files, but no test covers `dev` with an
editor entry yet. The editor build runs the
browser SDK exposed next to the CLI as `browser-sdk`
(`scripts/scaffold/expose-browser-sdk.sh`), with the Lix Haxe shim on `PATH`,
`lix download` run in `packages/gutenberg`, and its `build-tooling` installed.

## Server HXX in the markup package

A plugin project keeps its server HXX in the package `<entry package>.markup`
(for `typed.news.Site`, the directory `src/typed/news/markup`). Functions there
may return `ServerMarkup` and return markup directly; a filter callback in the
package may return `ServerMarkup` where WordPress filters a `String`:

```haxe
package typed.news.markup;

final class TitleBadge {
    public static function decorate(title:String, postId:Int):ServerMarkup {
        return <span class="typed-title" data-title={title}>{title} <small>#{postId}</small></span>;
    }
}
```

```haxe
WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, TitleBadge.decorate)]});
```

Plain `wphx build` (and `check` and `build --dry-run`) then, during
`haxe-typing-and-plan`:

1. types the project as before, but sees only the signatures of the markup
   package (stock Haxe does not run server HXX);
2. compiles every module of the package, and the project code it calls,
   through reflaxe.php with server HXX enabled, as a library build in the PHP
   namespace `<plugin namespace>\Markup` (`Typed\News\Markup`). The plugin's
   declared namespace is unique to the plugin, so two plugins that compile the
   same Haxe helper class get two different PHP classes. This compile also
   checks every markup callback in the plugin plan (see below); and
3. writes the classes to `includes/markup/`, requires them from
   `includes/autoload.php` in reflaxe.php's load order, and generates an
   adapter method that type-checks the hook's arguments and returns the
   markup class's already-escaped string:

```php
public static function decorate($title = null, $postId = null) {
	if ( \is_string( $title ) && \is_int( $postId ) ) {
		return \Typed\News\Markup\Hx_5_typed_4_news_6_markup_10_TitleBadge::decorate( $title, $postId );
	}
	...
}
```

When a caller passes arguments of other types, the adapter returns the incoming
value unchanged, as WordPress would without the plugin, and reports the call
with `_doing_it_wrong()` (shown when `WP_DEBUG` is on).

The adapter returns the callback's result to WordPress as is, so that result is
checked where it is produced. The plugin plan comes from the stock typing
compile, which saw only signatures, and a project macro can rewrite it.
Inside the reflaxe.php compile, every markup callback in the plan must be a
public static method that returns exactly `ServerMarkup` and takes exactly the
planned parameters, or the build fails as `WPHX2002` at that method. Neither an
`#if` that gives a callback another return type in the reflaxe.php compile nor
a rewritten plan can wire the adapter to a function that returns a plain
`String`. In that compile the project's source root has the lowest class-path
priority, and a project module in `wordpress.hx.*`, `reflaxe.*`, or `tink.*`
fails as `WPHX3602`, so a project cannot replace the SDK's escaping code or the
compiler. The guarantee covers code reflaxe.php compiles; compiler macros that
the project itself adds (`--macro`, `@:build`) are outside it, as ADR-012 says.

The markup package compiles only through reflaxe.php; nothing falls back to
stock Haxe. Code that reflaxe.php does not compile yet fails as `WPHX2002` at
its position. Stock Haxe code (other hook callbacks, route handlers, and their
helpers) may not use the markup package: a call, a reference, a subclass, or a
static initializer that uses it also fails as `WPHX2002` at that position, and
markup-package classes are excluded from stock output, which is also checked
to contain none (`WPHX5200`). A callback in the package must return `ServerMarkup`, a callback outside
it may not, a REST handler may not live in it, and no hook callback may take a
`ServerMarkup` parameter, because WordPress and other plugins can pass any
string to a hook. The generated classes pass the same PHP quality gate as the
other public files; their compiler-derived `Hx_<length>_<segment>` class names
are the one naming exception (`tooling/php-quality/toolchain.json`).

The markup compile runs the SDK exposed next to the CLI as `browser-sdk`
(`scripts/scaffold/expose-browser-sdk.sh`), from its `packages/hxx` directory
with the Lix Haxe shim, so `lix download` must have run there for the pinned
`tink_hxx` closure (`packages/hxx/dependency-lock.json`). It also needs
reflaxe 4.0.0-beta, installed with the `haxelib` next to that Lix shim
(`haxelib install reflaxe 4.0.0-beta`), as the server HXX gates use it. A
project without a markup package needs neither.

Limits: among the reviewed hooks only `the_title` filters a `String`; no admin
page or block render callback returns `ServerMarkup` yet; a markup function
with an `Array<String>` parameter (what `<for>` iterates) fails the PHPStan
level 6 gate as `WPHX3400`, because reflaxe.php declares it as a plain
`array` with no element type; and `wphx dev` with a markup package is
untested. `scripts/scaffold/test-plugin-markup.py` checks
byte-identical builds, the hand-reviewed goldens in `test/plugin-markup`, the
compile-negative cases (unsupported markup code, stock code that uses the
package, a callback signature that differs between the two compiles, and a
module in an SDK package), rewritten plans, a plugin with stock and markup
callbacks, and two such plugins together on WordPress 7.0.

## Installable plugin ZIP

`wphx build` writes `dist/<slug>.zip` next to the plugin folder
`build/wordpress/<slug>/`. A site owner installs it like any other plugin ZIP,
through Plugins > Add New Plugin > Upload Plugin. The server needs no Haxe,
Node, Composer, or build step. WP-CLI's `wp plugin install <zip>` uses the same
WordPress installer, but this repository does not test it.

The ZIP has one top-level folder, `<slug>/`, which WordPress uses as the plugin
folder name. It holds exactly the files of the published plugin folder:

- `<slug>.php`, the main file with the plugin header;
- `includes/`, the public PHP: bootstrap, autoloader, and the hook, REST,
  settings, and markup adapters and classes;
- `private/wordpresshx/`, the compiled Haxe classes of the private runtime, its
  class map, and `runtime-manifest.v2.json`, the inventory that ADR-018 puts in
  every plugin; and
- `blocks/<name>/` with `block.json`, `editor.js`, and `editor.asset.php`, when
  the plugin declares a block.

Everything that the plugin does not need at run time stays out:

- the build state in `build/wordpress/.wphx/` and `_GeneratedFiles.json`;
- the reproducibility report, which stays beside the ZIP as
  `dist/wordpress-hx-build.json`;
- Haxe source and tests;
- source maps and the source index, which ADR-014 keeps in a separate debug
  companion (not built yet); and
- any file that wphx does not own.

The ZIP is made from the same in-memory generation that the build publishes,
not by reading the build folder, so a `.DS_Store` or a hand-copied file in
`build/wordpress/<slug>/` never gets into it. There is no separate package
step, so the ZIP cannot be built from a missing or stale build.

Two builds of the same project give the same bytes. Entries are sorted, stored
without compression, dated 1980-01-01, marked as regular Unix files with mode
`0644`, and have no extra fields or comments. The ZIP contains no machine paths
or user names. Because the entries are not compressed, the ZIP is larger than a
compressed one would be.

If a file that wphx does not own is already at `dist/<slug>.zip`, the build
stops before it publishes anything and leaves that file as it is:

```text
wphx WPHX3306 [ownership-publish]: unowned destination already exists: dist/typed-rest.zip
  at dist/typed-rest.zip
  fix: Move or delete the file that wphx does not own at this path, then rerun; nothing was published.
```

Earlier CLI builds wrote the plugin ZIP as `dist/wordpress-hx.zip` with a
second top-level folder, `_wphx/`, so WordPress refused it ("No valid plugins
were found"). The next build removes that owned file and writes
`dist/<slug>.zip`. The site lane keeps its evidence ZIP at
`dist/wordpress-hx.zip`.

`scripts/scaffold/test-plugin-rest.py`, which `scripts/scaffold/test-production.sh`
runs, checks the layout and form above against hand-written rules, the refusal
of an unowned file, hand-added files staying out, and a byte-identical rebuild.
It then installs the ZIP in WordPress 7.0 with `Plugin_Upgrader`, as the upload
screen does, once with PclZip and once with ZipArchive. It activates the
plugin, calls its REST routes over HTTP, and deactivates and deletes it as the
Plugins screen does; after that the plugin's files and routes are gone.
`scripts/scaffold/test-plugin-blocks.py` and `test-plugin-markup.py` check that
the ZIP holds exactly the published plugin folder for a plugin with a block
(`block.json`, `editor.js`, `editor.asset.php`), for one with hooks, REST
routes, a block, and a settings page, and for one with a markup package. CI
installs only the REST plugin's ZIP in WordPress; the block and markup lanes
install the plugin folder, whose files the ZIP matches byte for byte.

Limits: there is no SBOM, license text or third-party notice, checksum file,
or signed provenance yet (`wordpresshx-sdk-101`); there is no `readme.txt`, so
the ZIP suits upload but not the WordPress.org plugin directory; and installing
a new version over an installed one is not tested.

## PHP trace command

Capture the native PHP exception as normal, then correlate it against the exact
source index from the same build:

```bash
wphx-sdk trace php failure.stack \
  --index debug-companion/source-index.json \
  --source-root project=/absolute/path/to/checkout \
  --format text
```

Use `--format json` for canonical machine-readable output. `--source-root`
resolves a declared logical root ID to local content; it is repeatable for
separate project or dependency roots. The index, map, generated PHP, and any
resolved source are authenticated before lookup. Paths in correlation metadata
stay normalized and project-relative. The CLI does not use the network, mutate
the stack or artifacts, search by basename, or guess a nearby mapping.

Native stack lines are always retained. A PHP line maps only when it has one
unique emitter-owned trace anchor. Missing coverage is reported honestly as
`native-unmapped`, `unmapped-no-anchor`, or `unmapped-no-layer` rather than being
promoted to an exact Haxe location.

Exit codes are stable:

- `0`: the valid trace was processed, including valid unmapped frames;
- `2`: usage or stack-input error;
- `3`: schema or integrity failure; and
- `4`: ambiguous correlation contract.

## Browser trace command

Correlate a captured Chromium stack against the source index from the same
browser build:

```bash
wphx-sdk trace browser browser.stack \
  --index debug-companion/source-index.json \
  --source-root project=/absolute/path/to/checkout \
  --source-root genes=/absolute/path/to/genes/source \
  --format text
```

The closed regular Source Map v3 reader validates Base64 VLQ segments and every
generated, intermediate, map, and resolved source hash before lookup. A proven
composed entry reports `mapped-composed`; an authenticated JS-to-TS/TSX-to-Haxe
chain reports `mapped-two-stage`. Unknown files, missing columns, and valid
unmapped segments retain their exact native frame without basename, suffix, or
nearest-line guessing. URL origins are transport details; the complete decoded
pathname is the file identity.

SDK-034 originally admitted the Genes 1.36.3/esbuild 0.27.2 fixture entry; G2.5
replays it with the active Genes 1.38.0 pin in
development, minified production, and two-stage modes. G2.4 separately projects
the same strict lookup contract through the exact SDK-033
`@wordpress/scripts` 31.5.0 entry in development and minified production. Its
real Chromium frames resolve through one authenticated composed layer to the
same Haxe token while preserving native frames and honest unmapped results.
This remains a bounded entry-and-mode claim; future entries and NextJsHx
adapters must be proven independently.

## Development and packaging

Development builds may keep an index, external map, and allowlisted local source
copy. A production install ZIP contains readable PHP or runtime JavaScript only,
according to the target package. A separately generated debug companion contains
the exact maps/index and generated TypeScript needed for correlation but no Haxe
source; it is content-bound to the production runtime. Operators provide source
roots locally when investigating a failure.

Run the complete deterministic compile, locked Node/PHP runtime, output snapshot,
package replay, path-privacy, and tamper suite from the repository root:

```bash
bash scripts/determinism/test-production.sh
bash scripts/project-cli/test-production.sh
bash scripts/php-quality/test-production.sh
bash scripts/scaffold/test-production.sh
bash packages/cli/scripts/test.sh
bash packages/cli/scripts/test-browser-source-correlation.sh
```

The project-command corpus compiles the `wphx` entry twice and compares the
generated trees, types the real Haxe fixture, and exercises the command through
exact Node 22.17.0 with networking disabled. It covers discovery, effective
input parity, public-environment invalidation, secret exclusion, no-write
commands, publication/replay/clean/provenance, tamper and ownership failures,
invalid locks/configuration/package graphs, links and special files, Haxe
failure, and the honest SDK-044 handoff.

The SDK-042 determinism gate copies the same accepted project into two fresh,
unrelated roots at different depths, varies source modes and modification
times, builds with the locked offline Node runtime, and compares every owned
file, mode, manifest byte, report, and ZIP byte. It independently parses the
ZIP policy and proves actionable failures for corrupted bytes, mode drift, and
missing artifacts before exercising the safe additive output-root migration
from the SDK-043 generation.

The `haxe` job in
[`.github/workflows/repository.yml`](../../.github/workflows/repository.yml)
runs these checks. The SDK-043, SDK-042, SDK-025, SDK-026, SDK-034, and G2.4
receipts that used to record them were retired on 2026-12-01
(`wordpresshx-4uh.4`).
