# Build and development loop

Status: SDK-040 collection, SDK-041 fail-closed publication, SDK-042
deterministic packaging, and the SDK-043 bounded `wphx` command foundation are
implemented and hosted verified. SDK-044's long-running compile/watch core,
managed Haxe server, last-good publication, and clean compiler shutdown are
implemented and locally production-gate verified. The typed Haxe development-
service plan now feeds a closed, strictly typed CLI decoder and generic external
service supervisor. Dependency ordering, collision-safe loopback ports, bounded
readiness, redacted environments, bounded graph restarts, and reverse shutdown
are locally runtime verified. The SDK-owned `wp70-release` WordPress process
provider is implemented and locally controlled-process verified, including its
generated Docker Compose v2 configuration. Its zero-configuration development
adapter and Haxe-authored browser client now provide automatic full-page reload;
the controlled provider boundary is locally proven in real Chromium. The native
plugin lane additionally infers that provider directly from its compiler
`PluginPlan`, mounts the exact generated tree, performs a fresh real WordPress
install and activation, and is locally production-gate verified through failed-
build retention, successful reload, and complete Docker cleanup. Next.js is an
optional integration boundary rather than a core service dependency.

## Developer surface

A scaffolded project has one default development command:

```text
wphx dev
```

The developer does not maintain HXML, PHP scripts, npm orchestration scripts,
or a second watcher configuration. `wphx build`, `wphx check`, `wphx inspect`,
`wphx clean`, and `wphx doctor` are the bounded one-shot companions. The
compile/watch-only form is:

```text
wphx dev --services=none
```

The generated `.wphx/bootstrap/*.hxml` files remain inspectable escape hatches,
not the ordinary interface.

## One effective graph

SDK-040 now produces `wordpress-hx.semantic-collector-inputs.v1`. It binds the
declaration sources, declared resources, public build environment value
digests, exact profile catalog, exact node schemas, collector implementation,
and every generated project-lock tool identity. Runtime secrets are absent.

SDK-041 provides the exact-hash, complete-stage, journaled manifest-last
transaction that preserves the last good generation. SDK-043 constructs
ADR-016's project, HXML/classpath, package, discovery, public-environment, and
tool graph from the strict generated bootstrap and lock. Its production corpus
reproduces the accepted fixture fingerprint exactly, including nested source
discovery and runtime-secret exclusion. SDK-044 now watches this same graph;
there is no separate handwritten list of directories that can silently omit a
macro, lock, resource, or newly discovered Haxe/HXX source.

Recursive source, HXX, and asset discovery uses portable non-recursive native
directory subscriptions. The small set of compiler-identity files is also
polled by content identity so edits remain visible on bind mounts whose native
file events are incomplete. Output, transaction, runtime, dependency, and VCS
roots are excluded by the authenticated graph.

## Implemented bounded lifecycle

`wphx build`, `check`, `inspect`, `clean`, and `doctor` share one project
resolver and one stage pipeline. One-shot builds type Haxe directly rather than
silently inheriting a developer compilation server. `build` stages a complete
generation privately and publishes through the SDK-041 owner; `check`,
`doctor`, `inspect`, and `build --dry-run` have no publication authority.

The generic site generation remains intentionally limited to CLI effective-
input metadata plus its reproducibility report and unsigned archive. Missing
PHP, browser, and asset producers remain explicit skipped stages. The generated
plugin lane has a registered structured PHP producer and ordinary installable
ZIP. The stable `wphx dev` entry performs an initial complete transaction,
starts an owned project-local Haxe wait server when its exact identity is safe,
and stays alive watching the effective graph. `--services=none` is a real
compile/watch-only mode.

For a generated plugin, its existing typed declaration is sufficient:

```haxe
WordPress.plugin();
```

After publication, the CLI reads the process-local compiler `PluginPlan`,
re-derives and validates the exact native emission, and infers the built-in
WordPress service only when no explicit service plan exists. A non-plugin site
or an advanced override can still declare the service explicitly:

```haxe
Dev.wordpress();
```

Both paths derive the stable ID, working directory, preferred port, bounded HTTP
readiness probe, restart policy, URL, and full-page reload mode. Typed options
override only what differs on the explicit path. No handwritten Compose file or
Docker image choice is part of the common path: the CLI derives a private
canonical mode-`0600` Compose configuration from typed compiler authority, the
exact `wp70-release` image lock, and its allocated loopback port. For a plugin,
the graph shares a named WordPress volume with a private installer, bind-mounts
read-only a private directory of complete copies of the published plugin (see
"Publishing into the running site" below), and mounts the one-file development
MU adapter through its own private read-only directory. The copies use mode
`0755` for directories and `0644` for files, so the native Linux Apache worker
can read them without asking application authors for filesystem setup; the
Haxe publication boundary enforces the same modes on the generated plugin in
`build/` after every generation and ownership no-op. It installs WordPress
and activates the plugin before readiness can pass. The installer starts only
after an exec-form healthcheck proves the pinned image has completed the
required WordPress core, include, configuration, and MU-adapter files in that
shared volume and the main file of the live plugin copy exists; the
configuration counts as complete only once
`wp-config.php` ends with its `wp-settings.php` require, because the image
creates that file empty and fills it after copying WordPress. It passes
database and administrator secrets through required environment interpolation,
never embeds secret values in the file, passes only a closed Docker CLI
host-environment allowlist, runs Compose without a shell, and removes its
generated files, containers, and network after bounded shutdown. A plugin's
site keeps its database, `wp-content`, and WordPress files volumes and its
stored passwords for the next run in the same project directory; `wphx dev
--fresh` deletes them first, and a lock file keeps a second `wphx dev` from
taking over a running site. An explicit `Dev.wordpress()` site, which wphx
does not install, still loses its volumes on shutdown.
The inferred readiness probe additionally waits for the private installer's
flushed completion sentinel, an HTTP `2xx`, and the exact active-plugin response
header emitted at WordPress's native `send_headers` boundary, so an install-page
response cannot publish a premature ready event. A timeout reports only the
last status and whether the sentinel/header were observed; it never reports
header values, capabilities, secrets, or private paths.

Both the inferred plugin path and `Dev.wordpress()` derive automatic
development reload.
The CLI embeds a browser client authored in strictly typed Haxe, compiled by the
repository's pinned Genes (`packages/gutenberg/dependency-lock.json`), and
bundled deterministically by pinned esbuild 0.27.2. It serves that asset and an event stream from a loopback-only endpoint
guarded by a fresh 256-bit capability and the exact admitted WordPress origin.
A secret-free development MU-plugin adds the client at the WordPress footer
boundary. Its private runtime directory is mode `0755` and the generated PHP is
mode `0644`, so the native Linux Apache worker can traverse and read the
read-only mount. Its PHP body runs in a private static closure so the adapter
cannot leak or overwrite WordPress/plugin globals; its URLs and capability
arrive only through required runtime interpolation, not generated source or
Compose bytes. The Compose and bootstrap files remain mode `0600`. A failed
build sends nothing. A complete
manifest-last publication sends one reload. Shutdown closes the stream and
removes the private adapter. None of the client, endpoint, capability, or
adapter enters a production-owned artifact.

The exact WordPress 7.0/PHP 8.4 and MariaDB 11.4.5 images are runtime proven
independently by SDK-090 and now also run together through plain `wphx dev` for
the generated-plugin lane. That proof is bounded to a fresh plugin development
install; it is not a complete generated-site or production-hosting claim.

`Dev.service({...})` is the explicit, no-shell external-process escape hatch:
Haxe derives an admitted executable from its exact lock component and defaults
omitted argv to `[]`. For admitted services the CLI authenticates the current
compiler generation, starts processes without a shell in dependency order,
waits for typed bounded readiness, and owns their complete lifecycle. It does
not invent commands or infer an executable outside the closed component
mapping. Generic external services receive no automatic browser injection;
their reload behavior remains an explicit typed integration boundary.

## Deterministic clean-build oracle

Every bounded build derives one canonical artifact set in memory before live
publication. The transaction contains the effective-input document,
`dist/wordpress-hx-build.json`, and `dist/wordpress-hx.zip`. The report binds
the exact project/profile/toolchain fingerprint and every payload path, byte
length, SHA-256, and normalized mode. The Haxe ZIP32 writer uses sorted portable
paths, entries compressed by its own deflate encoder (`Deflate.hx`; stored when
that does not make them smaller), the 1980 ZIP epoch, regular-file mode `0644`,
no extra fields, and no archive or entry comments. It has no host `zip`, Python, zlib,
locale, timezone, mtime, or permission input.

The writer fixes only the container: the bytes of each entry come from the
compilers and bundlers. The `cross-platform` CI jobs build Recipe Cards from
one commit on Linux and on macOS, both x86_64 (the macOS one in another time
zone and locale) and require every file of `build/` and `dist/` to have the
same bytes (`scripts/examples/test-cross-platform-build.py`). A comparison is
valid only for builds of the same Git tree. An earlier report of different
Linux and macOS digests (wordpresshx-sdk-plan.6.33) compared a pull request's
CI build, which is the merge with `main`, with a local build of the branch
head. Built from the same commit on a macOS 15 arm64 machine and in a Linux
x86_64 container, the two trees were identical.

The plugin lane uses the same writer for an installable plugin ZIP. It writes
`dist/<slug>.zip` instead of `dist/wordpress-hx.zip`, and the ZIP holds only
the emitted plugin files below one top-level `<slug>/` folder. The report stays
outside it as `dist/wordpress-hx-build.json`. WordPress's plugin installer
(`WP_Upgrader::install_package`) uses a ZIP's only top-level folder as the
plugin; with more than one top-level entry it looks for the plugin file at the
ZIP root instead. When the report was a second top-level folder, `_wphx/`, the
root had no plugin file, so WordPress refused the ZIP.
[`packages/cli/README.md`](../../packages/cli/README.md#installable-plugin-zip)
describes its contents and the WordPress install check.

The SDK-042 gate compiles the Genes CLI twice, then builds the same fixture in
two unrelated fresh roots with deliberately different input mtimes and modes.
It byte-compares the complete ownership manifest, generated artifacts, report,
and archive, validates the archive independently, scans for host/temp/user path
leaks, and exercises path-specific byte/mode/missing diagnostics. A safe
additive ownership-root migration admits the new distribution root from an
SDK-043 generation; removing or rewriting an existing root remains forbidden.
This clean-build result is the oracle SDK-044 incremental generations must
match before they can be promoted.

## SDK-044 `wphx dev` lifecycle

The stable lifecycle is:

1. Discover the project and validate its generated lock without modifying it.
2. Run one complete build into a private transaction and publish it only after
   all target validators pass.
3. Start a project/toolchain/profile-bound Haxe wait server only when its
   compatibility identity is exact; otherwise compile directly.
4. Supervise the built-in WordPress service and any admitted extension service,
   select collision-safe loopback ports, and use bounded readiness probes.
5. Watch the effective graph, debounce and coalesce bursts, then invalidate the
   smallest stage whose isolation is proven. Ambiguity triggers a full build.
6. Promote a complete transaction atomically and request browser reload only
   after the ownership-manifest commit marker is durable.
7. On a compile or validation error, keep the last known good site running and
   report the Haxe source span. A failed target never publishes sibling target
   metadata.
8. On Ctrl-C, child failure, or watcher restart, stop owned processes in reverse
   order and leave no repository-local Haxe server or stale child behind.

The implemented core covers the initial atomic build, project-bound compiler
lease, conservative full rebuild, 100 ms sorted/deduplicated coalescing,
single-flight serialization, edit-during-build stability checks, exact
last-good retention, manifest-last generation admission, and compiler cleanup.
The CLI consumes only a newly generated canonical semantic plan bound to the
exact project, profile catalog, and project lock. Its external-service runtime
proves dependency-order startup, HTTP/log/TCP readiness, collision recovery,
bounded full-graph restart, environment allowlisting, reverse shutdown, and no
leaked container process. The built-in WordPress path additionally proves
private canonical generated configuration, exact image-lock selection, secret
placeholder transport, Compose v2 syntax, normal teardown, and that an ordinary
Haxe source edit does not restart an unchanged service graph. Reload requests
are emitted only after publication. The Haxe/Genes browser client, capability-
protected loopback stream, derived WordPress adapter, failed-build suppression,
and exactly one successful full-page navigation are locally runtime proven in
real Chromium against the controlled provider boundary. The generated-plugin
corpus additionally runs the exact image pair, proves install and activation
before HTTP readiness, observes the same post-commit reload stream, retains the
last-good mounted bytes after a failed Haxe generation, and removes all owned
runtime resources on shutdown. The generic metadata-only site lane still has no
deployable site output. When isolation is not proven, every change takes the
full atomic path. An optional Next.js package must bring its own typed adapter
and evidence; core does not hard-code a Next provider or native-HMR claim.

Shutdown (`wordpresshx-sdk-plan.6.6`, `.6.36` and `.6.53`): SIGHUP, from a
closed terminal, runs the same shutdown as Ctrl-C and SIGTERM, and a failed
write to the output does too. A second Ctrl-C or SIGTERM during the shutdown
kills every owned process at once and names what may still run. The compile
server leads its own process group, so a stop also reaches the real Haxe
server that the Lix shim starts. What a killed `wphx dev` leaves is cleaned up
by the next start: the server of its lease, and its temporary directories,
whose names record the process that made them. The CLI README's "Stopping
`wphx dev`" section has the details and the tests.

CI and one-shot `wphx build` use bounded direct compilation. They never start an
unbounded watcher or inherit a developer's compilation server.

### Publishing into the running site

Decision (`wordpresshx-sdk-plan.6.8`): the plugin code that a request to the
development site loads with `include` or `require`, and the plugin files it
opens through `__DIR__` or `__FILE__`, come either all from the previous
generation or all from the new one, never a mix; a failed publish leaves the
previous generation live. A path that a request builds from `WP_PLUGIN_DIR`
(`WP_PLUGIN_DIR . '/<slug>/...'`) goes through the link again, so a
`file_exists()` or file read on it can see a copy that became live after the
request started.

The ownership transaction replaces the files of `build/wordpress/<slug>/` one
at a time; its manifest is the commit marker, not a moment that readers can
observe. While the site bind-mounted that folder, a request that arrived during
a publish could load an old main file with a new helper, or a new `block.json`
with an old render file. With the real `ArtifactOwner` and the pinned image,
more than half of the requests made during a series of publishes mixed two
generations or failed to load a file.

The site therefore runs copies. After the ownership transaction commits, and
before the browser reloads, `wphx dev` copies the plugin folder to
`.wphx/runtime/<site>.plugin/g-<digest>/` (`PluginGenerations`), a folder that
it never changes afterwards, and writes the copy's name to `current` beside it
with one rename. The containers mount that directory read-only at
`/opt/wordpresshx/plugin`. In the container, `wp-content/plugins/<slug>` is a
symbolic link; the development MU adapter, which WordPress loads before
plugins, points it at the copy that `current` names, clears PHP's realpath
cache and sets `opcache.revalidate_path`. Requests change the link one at a
time under an exclusive `flock` of `wp-content/plugins/.<slug>.lock`, each
from a read of `current` made while it holds the lock; `current` only moves
forward, so a request that read an older name cannot point the link back. PHP resolves the link once per
request and gives every file the copy's real path (`__DIR__`, realpath cache,
opcache keys), so a request loads one copy throughout. WordPress supports
symbolically linked plugins (`wp_register_plugin_realpath`), so plugin
basenames, URLs and activation hooks stay those of `<slug>/<slug>.php`, and
Apache serves static files through the link. A copy is removed a minute after
a newer one replaced it (by the first publish after that), and the directory
when the site stops; a copy is renamed away before its removal, so a `g-` name
always holds a complete copy. A failed copy leaves `current` unchanged,
reports `WPHX2335`, skips the reload, and is tried again after the next build.
The ownership transaction, its journal and its recovery are unchanged. The
copy is read from `build/` after this `wphx dev`'s own publish has committed
and `DevelopmentPlugin` has compared the plugin's PHP and `block.json` with
the build's emission; a `wphx build` or `wphx clean` run from another terminal
at that moment could still change what it reads.

Rejected, with the evidence that decided:

- Swapping `build/wordpress/<slug>/` (or a mounted copy of it) with a directory
  rename: a bind mount keeps the old directory's inode, so the container never
  sees the new one, and `build/` must stay a plain directory with the bytes the
  build owns.
- Mounting a parent folder and swapping a directory inside it: Docker Desktop
  shows the swap within milliseconds, but the paths stay the same in each
  generation, so a request that spans the swap, and opcache entries that
  revalidate at different times, still mix generations.
- Flipping a symbolic link on the host inside a mounted parent: Docker Desktop's
  file sharing keeps the replaced link, and `readlink` returns `EINVAL` until
  the folder is listed again. Replaced regular files are visible at once, which
  is why `current` is a file and the link lives in the container.
- A stable loader file at `wp-content/plugins/<slug>/<slug>.php` that requires
  the live generation. The plugin's `__FILE__` points into the generation
  folder in the chosen design too; the difference is what maps it back.
  WordPress registers a realpath mapping (`wp_register_plugin_realpath`) only
  for a plugin whose folder or main file is a link, so with a regular loader
  file `plugin_basename()`, `plugins_url()` and activation hook names computed
  from the real code's `__FILE__` would no longer be `<slug>/...`. The loader
  would also have to repeat the plugin header, and the assets would need URLs
  inside the generation folder, where the linked folder lets Apache serve them
  at the installed URLs.
- A maintenance or lock signal during the swap: it does not stop requests that
  started before the signal, and opcache still revalidates files one at a time.

Without `opcache.revalidate_path`, opcache keeps the main file that it compiled
through the old link target and serves that copy until the copy is removed,
after which loading the plugin fails; without clearing the realpath cache, each
Apache worker keeps an older copy for up to two minutes.
`packages/cli/scripts/test-dev-plugin-generations.py` checks the decision with
the real deploy code and MU adapter in the pinned image under continuous
requests, and `scripts/scaffold/test-plugin-production.py` checks the mounts,
the link and a publish on real WordPress.

## Proven patterns and adaptation

The development contract adapts the exact-input discovery, managed compiler
server, debounced watcher, and stable-output promotion lessons from the pinned
`haxe.elixir.codex` reference. The owned-process cleanup boundary also adapts
the ensure-owned lifecycle lesson from `haxe.ruby` and bounded
SIGTERM-to-SIGKILL lesson from Genes. WordPressHx keeps those concepts in its
own CLI/build layer: it does not depend on Mix, Phoenix, Rails, a sibling
checkout, or any copied sibling bytes.

`wphx dev` sends the plugin's typing compile, its settings check and its
private PHP compile to one `haxe --wait` server for the whole session
(`wordpresshx-sdk-plan.6.3`), and its editor (Genes) compiles too
(`wordpresshx-sdk-plan.7.9`). The markup (reflaxe.php) compile still runs
directly. Haxe 4.3.7 keeps one cache for each set of defines
and reuses the typed module of a file whose modification time, read in whole
seconds, has not changed, so:

- every path that a server request names in a define or on the class path
  comes from one private directory per server (`CompileServerSession`), and
  the compile-time API in it is rewritten only when its bytes change;
- each request types every module of the project's source and test roots
  again (`WordPress.retypeProjectSources`). A file saved twice within one
  second keeps its time, `WordPress.plugin` writes the plugin plan only while
  Haxe types the entry point, and the boundary check makes the markup
  package's classes extern after typing; a reused module would miss all three.
  So would each check that compares several modules, such as one hook name
  declared by two fields (`WPHX7110`): its macros collect the facts of one
  compile, and a reused module would add none. `check_warm_declarations` in
  `packages/cli/scripts/test-project-api.py` compares both kinds of compile;
- each kind of request (typing, settings check, private PHP and each editor
  script) has a compile server of its own (`RequestServers`), started when it
  is first needed. A Haxe server has one macro interpreter, but one module
  cache for each set of defines. When requests with different defines take
  turns on one server and both load a macro class, each replaces the other's
  copy. Haxe then resets the statics of the newest copy only, while macros
  that were not replaced still use an old copy. The define `no-macro-cache`
  avoids this too, but every request then builds a new interpreter, the server
  keeps the old ones in memory, and Genes loses the state that it keeps
  between requests. `packages/cli/scripts/test-dev-block-saves.py` checks this.

A warm request therefore reuses the standard library, the compile-time API and
the SDK libraries, and types only the project's own modules. `wphx check` and
`wphx build` never use a compile server.
`packages/cli/scripts/test-warm-server.py` edits a plugin step by step under
`wphx dev` and requires the published plugin to equal a cold `wphx build` of
the same source after every step.

The editor compiles follow the same rules (`wordpresshx-sdk-plan.7.2`). They
pass `WordPress.retypeProjectSources` too: `WordPress.plugin` collects the
registrations that `EditorEntry` replays, and the Gutenberg block builder
writes the block plan and each `block.json`, only while Haxe types the entry
point and the blocks. They also check the editor package for values that can be
null (`WordPress.requireNullSafety`), as the typing compile, which sees that
package as stubs, checks the rest. Every module that lowers browser HXX
depends on the profile's catalog files, so a changed catalog reaches cached
SDK modules such as `EditorSidebar` too
(`packages/gutenberg/scripts/test-warm-hxx-profile.py`).

On the server (`wordpresshx-sdk-plan.7.9`), the editor compiles keep their
compile-time API, plans, `block.json` folder and TSX output in the session's
`editor` directory, so their define set, and so their cache, stays the same
from save to save beside the typing compile's; Haxe evicts neither. Each
script's folder is emptied before its request, as a direct compile starts in a
new one. The Lix shim sends each request (`--connect`), because it resolves
`-lib genes-ts` and `-lib tink_hxx` from the browser SDK's `haxe_libraries`
exactly as a direct compile does. A shim that cannot reach the server prints
that and exits with status 0, so a request that wrote no TSX entry fails, and
wphx dev checks the server and compiles directly when it is gone. The shim
adds `--haxe-version` to a request, which only a server started through the
shim reads, so the requests use the server only when `haxe` on PATH is the Lix
shim, and only when the SDK's `.haxerc` names the Haxe version of the project
lock, which the server runs; otherwise the editor compiles run directly.

### Using the last editor bundle again

The editor compiles run for every save that is compiled, but webpack does not
(`wordpresshx-eavc`). Most saves of server code leave the generated TSX as it
was, and the bundle is made of that TSX and of the bundler. So the compile
server session keeps the last bundle of each editor script in memory
(`LastEditorBundles`), and a build uses it again when all of these are as they
were when it was made:

| Input | Compared by |
| --- | --- |
| Every file of the folder that webpack bundles: the TSX that this build's editor compile wrote, and the bundler's `package.json` | content |
| The bundler's `package-lock.json`, and npm's record of what it installed (`node_modules/.package-lock.json`) | content |
| Each file outside that folder that webpack read, such as a JavaScript file that a view names with `@:jsRequire` and a path | size, times and inode |
| Each file that webpack looked for there and did not find | still absent |
| The files of the bundler: `webpack.config.cjs`, each file of webpack, Babel and other packages that its main process loaded, Terser, and all of `@wordpress/scripts` with its `.browserslistrc`; about 2,800 | size, times and inode |
| The Node that runs it | path, size, times and inode |

The bundler itself lists the files of the third to fifth rows
(`WordPressHxBundleInputs` in `webpack.config.cjs`), so no list has to be
maintained by hand. An operating system changes a file's change time (ctime) on
every write and rename, so comparing it never misses a change; it can only make
webpack run for a file that was touched and holds the same bytes. A file that
changed or disappeared less than a second before the bundler started, or while
it ran, may have been read before that, so then the bundle is not kept.
Neither is it when the list could not be complete: when webpack used the names
in another directory, or a loader other than Babel's built a module, because
such a loader can look for its settings beside the file and not tell webpack.

Two limits. A file of an installed package that the bundler reads without
loading it in its main process, such as a `package.json` or a worker's own
script, or loads as an ES module, counts only through npm's record: `npm install` is seen, an edit by hand
of such a file is not. And the exchange of a directory above the bundler or
above the compile server's folder while webpack runs is not seen.

What cannot change while a session lives needs no comparison: the `wphx`
version, the project, the bundler's arguments and environment, and the folder's
path. Without a session (`wphx build`, `check`, and a `wphx dev` whose editor
compiles run directly) nothing is kept and webpack always runs. Everything that
wphx does around the bundle runs in every build: the typing with its error
positions, each `block.json` and stylesheet, and the checks of script handles.

Rejected: deciding from the saved file's place in the project, because the
entry point and shared classes reach both sides; and webpack's own file cache,
which starts webpack anyway and lives on disk without a bound.

`packages/cli/scripts/test-dev-bundle-reuse.py` changes one input at a time and
compares the plugin with a cold `wphx build` after each step.

`packages/cli/scripts/test-warm-editor.py` checks both halves. Its default mode
replays wphx's editor compile of each editor example through one server, edit
by edit, and requires every request to write the same TSX, block plan,
`block.json` files and editor plan as a compile without a server. With
`--dev` it runs `wphx dev` on Recipe Cards and, after each edit (a block view,
an edit within the same second, the entry point, a sidebar added and changed,
an error and its fix, a stopped server), requires the published plugin and its
ZIP to equal a cold `wphx build` of the same source, and every editor compile
to be a server request that types again only the project's modules.
