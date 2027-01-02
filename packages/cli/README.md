# WordPressHx CLI

`wphx` is the command a plugin author runs. `wphx build` turns a Haxe and HXX
plugin project into an ordinary WordPress plugin folder and an installable
ZIP; `wphx check` runs the same compile-time checks without writing files;
`wphx dev` runs the plugin in a local WordPress 7.0 site.
[Why WordPressHx](../../docs/why-wordpresshx.md) explains what those checks
catch that hand-written PHP and JavaScript do not. The package is not
published; [build it from this checkout](#build-wphx-from-this-checkout), or
[make the package yourself](#install-wphx-from-its-npm-package).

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
Lix package 15.12.4 (reported CLI 15.12.2), hxnodejs 10.0.0, and Node 22.17.0.
Genes is the repository's one Genes pin, the `compiler` entry of
[`../gutenberg/dependency-lock.json`](../gutenberg/dependency-lock.json), which
also builds the editor half of every plugin; `haxe_libraries/genes-ts.hxml` is
generated from it by `python3 scripts/lib/genes_pin.py write`. The SDK-034 browser evidence closure additionally pins esbuild 0.27.2,
playwright-core 1.58.2, and the Playwright image's exact platform children:
browser 145.0.7632.6 on Linux AMD64 and 145.0.7632.0 on Linux ARM64. Both
platforms produce byte-identical deliberate-failure stacks and source
correlations. The test harness authenticates and invokes the Haxe shim adjacent to
the active Lix executable, so scoped libraries do not depend on whichever
system Haxe happens to appear first on `PATH`. SDK-025 required no Genes source
change or pull request.

## Build `wphx` from this checkout

The package is not published, so build `wphx` from a clone. From the
repository root:

```bash
npm --prefix packages/cli run build
(cd packages/cli && npm link)
```

The first command runs [`scripts/build.sh`](scripts/build.sh). It needs Lix
with Haxe 4.3.7 (`npm install --global lix@15.12.4`, then
`lix install haxe 4.3.7 --global`), a Node in `^22.17.0 || ^24.11.0 || ^26.1.0`
with the npm it ships ([Node and npm versions](#node-and-npm-versions)), PHP 8,
Python 3 and curl, and it does three things:

1. It runs `lix download` in `packages/cli`, which installs the Haxe
   libraries that package pins and, if they are missing, Haxe 4.3.7 and Neko.
   The Lix `haxe` shim calls Haxe's `haxelib`, even for `haxe --version`, and
   that `haxelib` needs Neko, which `lix install haxe` does not download. The
   build then checks that `haxe --version` in `packages/cli` prints 4.3.7;
   otherwise it stops and prints what that command printed. Then it installs
   the rest of what a plugin build needs: the pinned Haxe libraries of
   `packages/gutenberg` and `packages/hxx`, reflaxe 4.0.0-beta among them
   (`lix download`), the Gutenberg build tooling (only its `dependencies`, with
   `npm ci --omit=dev`; [the advisories
   page](../../docs/security/wp70-build-tool-advisories.md) explains the
   split), and the exact PHP quality tools
   (`scripts/php-quality/install.sh`, which also runs `composer audit` and so
   needs the network).
2. It compiles `profiles/wphx.hxml` with Genes into `build/wphx.js`, the file
   `package.json` names as the `wphx` bin, and makes it executable. The
   compile needs only the Haxe libraries of `packages/cli`, so the other
   installs (`npm ci --omit=dev`, the PHP quality tools, and the libraries of
   `packages/gutenberg` and `packages/hxx`) run in the background
   while it runs. The output of each install is printed when the compile ends,
   under the install's name, and a failed install fails the build. When the
   build stops early, it waits for the running installs to finish, so that it
   never leaves a half-written `node_modules` or `vendor` directory behind.
   The build tooling install
   (`packages/gutenberg/scripts/install-build-tooling.sh`) writes
   `node_modules/.wphx-installed-lock`, with the `package-lock.json` digest
   and the install command, only after `npm ci` succeeds. A later build skips
   the install only when that marker matches the current lock, so a checkout
   whose lock changed, or whose install was interrupted, is installed again.
   A complete install for the repository's checks (`install-build-tooling.sh
   --full`, devDependencies included) also counts.
3. It links two directories next to `build/wphx.js`, where wphx looks for
   them: `build/php-quality` to `tooling/php-quality`, the PHP quality gate
   that `check` and `build` run (without it they fail with `WPHX3400`), and
   `build/browser-sdk` to the checkout, from which the editor and server HXX
   builds run.

The result runs only from this checkout; [the npm
package](#install-wphx-from-its-npm-package) runs anywhere. Each run replaces `build/` completely. `scripts/test.sh` deletes `build/` and writes
the trace-only `wphx-sdk` entry (`build/index.js`) there, so run the build
again after it.

`npm link` links the package into npm's global directory, so `wphx` is on
`PATH` wherever npm's global `bin` directory is. The link points at the
checkout, so a later build needs no new link. Build before you link: npm skips
a bin whose file does not exist yet. Without a writable global npm directory,
run `node <checkout>/packages/cli/build/wphx.js` in place of `wphx`.

A project uses the linked `wphx` on your `PATH`. The `package.json` that
`wphx new` writes does not name `@wordpress-hx/cli`, because that package is
not on any registry yet. If you name it yourself, give an exact version, not a
range or a `file:` path (`WPHX1013`).

### Install `wphx` from its npm package

The package is not on any registry yet. This makes it from the `wphx` that the
build above wrote, and installs it. `pack.sh` needs a Git checkout, because it
packs only files that Git tracks:

```bash
bash packages/cli/scripts/pack.sh "$HOME"      # prints the path of the .tgz file
npm install --global "$HOME/wordpress-hx-cli-0.0.0.tgz"
wphx setup
```

After that, `wphx` does not need the checkout. The computer needs Node, Lix
(`npm install --global lix@15.12.4`), PHP 8 and curl, and Docker for
`wphx dev`.

The package has only the files of this repository that a build reads, about
500 files in 2 MB, with the license of WordPressHx (`LICENSE`) and those of the
work of others in it (`third-party-licenses.txt`). `wphx setup` downloads the
rest, once for each computer:

- Haxe 4.3.7, Neko and the pinned Haxe libraries, with Lix, into Lix's own
  folder (`~/haxe`). Each version has its own place there, so your other Haxe
  projects keep theirs.
- The bundler of WordPress (`@wordpress/scripts` and what it needs, about
  560 MB on disk), with `npm ci` from the lock file in the package.
- The PHP checks (about 50 MB on disk), with Composer 2.10.2, whose SHA-256 wphx
  checks. Your own Composer settings do not apply, except a login in
  `COMPOSER_AUTH`.

The bundler and the PHP checks go into `~/.cache/wordpress-hx/tools`, or below
`XDG_CACHE_HOME` when it is set. A folder's name has a digest of the versions in
it and of the kind of computer. So two versions of wphx share a folder only when
they use the same tools, and you can delete the folders at any time and run
`wphx setup` again. An install that stops half-way leaves no folder that a build
would use.

No other command downloads tools. Before `wphx setup` has run, `wphx new` makes
a project and reminds you, and a build stops before it compiles anything:

```text
wphx WPHX1201 [configuration]: the tools that a build runs are not installed: Haxe, the bundler of WordPress or the PHP checks
  fix: Run `wphx setup`. It downloads them once for this computer; a build never downloads anything.
```

In a project, `wphx doctor` says which tools are there and in which folder. It
also names the folders of other versions of wphx, which you can delete:

```text
  ✓ setup.bundler: in <home>/.cache/wordpress-hx/tools/bundler-1f0c7d3a9be24c58
  ✓ setup.haxe: in <home>/haxe
  ✓ setup.other-folders: <home>/.cache/wordpress-hx/tools/bundler-77e1b0c2d4a96f35
  ✓ setup.php-checks: in <home>/.cache/wordpress-hx/tools/php-checks-c04a55d1e2b7f689
```

When a program is missing or a download fails, `wphx setup` ends with `WPHX1202`
and the program's own message. Run it again after you fix the cause; it keeps
what is installed. In CI, run it on every job and cache the two folders `~/haxe`
and `~/.cache/wordpress-hx`.

`scripts/test-package.py` installs the package outside the checkout, with an
empty home folder, stops a `wphx setup` half-way and runs it again, and checks
that Recipe Cards, a new plugin and a new theme get the same files, byte for
byte, as with the checkout's `wphx`. With `--dev-site` it then runs `wphx dev`
of the package with its WordPress site, and changes the Haxe code once. It runs
on Linux in the `cross-platform (ubuntu-24.04)` CI job.

On Windows, use WSL 2: `wphx` runs there as on Linux, though no check runs in
WSL itself. Outside WSL, `wphx new` makes a project, but `wphx setup` stops and
says so, and nothing builds.

### npm packages in a project

`npm install` works in a project: for a package that a block's editor view uses
([npm packages in the editor](#npm-packages-in-the-editor)), or for a tool such
as a linter. npm and you may change `package.json` and `package-lock.json`, but
wphx requires `"packageManager": "npm@10.9.2"`, `"lockfileVersion": 3`, and in
`scripts` the four entries that `wphx new` writes and no others. Both files are inputs of the
build. Only the packages that the browser code uses go into the plugin.

A project that `wphx new` or `wphx init` wrote before 2026-12-25 names
`@wordpress-hx/cli` `0.0.0` as a dev dependency. wphx still builds it, but
`npm install` fails there with `E404`, and would fetch someone else's package
if another owner ever registered the name. Delete that line from
`package.json`; the next `npm install` also removes it from
`package-lock.json`. Then run [`wphx lock`](#the-project-lock).

`scripts/examples/test-first-vertical.sh` builds the CLI with this command
before it builds and checks Recipe Cards, in the `haxe (examples)` CI job, and
`scripts/examples/test-quick-start.sh` runs the root README's quick start with
it, in the `haxe (cli)` CI job.

### Exit statuses

The status of a command says what to repair, so that a CI script or a coding
agent can act on it without reading the message:

| Status | Meaning |
| --- | --- |
| `0` | The command did its work. |
| `2` | The command line is wrong, or there is no project here. |
| `3` | A file of the project's setup is wrong or out of date, or a built file was changed by hand or cannot be written over. |
| `4` | `--profile <id>`, which no command needs, names another WordPress profile than the project's. |
| `5` | The code needs a change: Haxe refused it, a build check or a test failed. |
| `6` | The computer needs a change: a tool is missing, did not start or did not finish. |
| `7` | A service of `wphx dev`, such as its WordPress site, failed. |
| `70` | A fault in `wphx` itself. |

`wphx dev` ends with `130` after Ctrl-C, `143` after SIGTERM and `129` when its
terminal closes.

### The project lock

`.wphx/project.lock.json` names the `wphx` that builds the project, with its
compilers and tools, and holds a checksum of `wordpress-hx.json`. Commit it.
When it does not fit, every command that builds or checks the project stops with
`WPHX1019`:

```text
wphx WPHX1019 [profile-resolution]: wordpress-hx.json changed after the project lock was written
  at .wphx/project.lock.json
  fix: Run `wphx lock`: it writes the project lock for this wphx and this wordpress-hx.json. Then commit what it changed.
```

Run `wphx lock` after you change `wordpress-hx.json` or install another version
of `wphx`, and when the lock has a merge conflict. It writes the lock again,
and `.wphx/bootstrap/project.hxml` and `.haxerc` when they differ, and names
each tool that is new or changes. It uses no network and builds nothing. No other command
changes the lock, so a project never moves to other tools by itself. To keep
the old tools, use the `wphx` that wrote the lock.

### Node and npm versions

wphx supports Node `^22.17.0 || ^24.11.0 || ^26.1.0`, with the npm that each
of them ships (`^10.9.2 || ^11.0.0`). The `engines` of a project that
`wphx new` writes, of the examples, of this package and of the Gutenberg build
tooling name the same range. CI checks exactly three versions:

- the CI jobs that build with wphx run Node 22.17.0 with npm 10.9.2;
- the `node (24.24.0)` and `node (26.1.0)` jobs run the README quick start on
  that Node with its npm 11, so they build and link wphx and install the
  Gutenberg build tooling there. `scripts/examples/test-node-range.py` then
  builds Recipe Cards on that Node and on 22.17.0, and every file under
  `build/` and `dist/`, the plugin ZIP among them, must have the same bytes.
  Both builds use the tooling that npm 11 installed, so this shows that the
  Node runtime does not change the output; it does not compare an npm 10
  install with an npm 11 install.

Other versions in the range are expected to work, as patch releases of a Node
line normally do, but no check runs on them. The recovery and rollback paths
of the generated-file owner are tested only on 22.17.0, in the Docker image of
`scripts/ownership/test.sh`.

On a Node or npm outside the range nothing refuses to run. `wphx doctor`
passes with a warning:

```text
Doctor: passed
  ! runtime.node: 22.14.0 (outside the supported range ^22.17.0 || ^24.11.0 || ^26.1.0)
    fix: Use a Node in the supported range, ^22.17.0 || ^24.11.0 || ^26.1.0, which ships a supported npm; CI checks Node 22.17.0, 24.24.0 and 26.1.0, for example `nvm install 26.1.0`. wphx may work on Node 22.14.0, but no check runs on it.
```

`wphx build` and `wphx check` print one `WPHX1018` warning and go on, and
`wphx dev` prints it once per session; when both Node and npm are outside the
range, the one warning names both. The same CI step checks the doctor and
`check` output on Node 22.14.0.

Haxe and Lix stay exact: 4.3.7, and Lix package 15.12.4. The project lock still
names Node 22.17.0 and npm 10.9.2, from the Docker image that the repository's
container checks use, as the reference toolchain; doctor no longer requires the
running Node and npm to equal it.

## Generated artifact ownership

SDK-041 adds the production Haxe implementation of
`wordpress-hx.ownership-transaction.v1` under
`wordpresshx.cli.ownership`. Emitters hand it a canonical next manifest and a
complete caller stage. The owner reruns the exact manifest validator callbacks,
rehashes every binary file, copies the complete tree below a private
same-filesystem transaction root, creates an exclusive lock and durable
self-digested journal, moves exact old bytes to backups, and publishes the new
manifest last as the commit marker.

`clean` removes only current manifest entries whose bytes still match. An entry
whose file was deleted is dropped from the manifest first
(`ArtifactOwner.forgetDeleted`), so a build writes the file again.
`adoptGenerated` keeps exact live bytes while transactionally relinquishing the
named entries. Recovery either finalizes a complete committed generation or
walks operations backward and restores exact prior hashes; unexpected live,
backup, lock, journal, or manifest bytes stop recovery without a force path.

This is the safety primitive used by `wphx build`, `wphx clean`, and the
implemented `wphx dev` last-known-good loop. SDK-044 supplies the long-running
watcher, compiler server, typed services, readiness, WordPress reload, and
shutdown engine.

Several `wphx` can work in one project, such as `wphx dev` and a `wphx build` or
`wphx check` beside it. They take turns: while one writes the built files, which
takes about a second, the others wait and, without `--json`, name the process
that they wait for. A command that waited for 30 seconds stops with status 3.
When a `wphx` was killed in the middle of its write, the next build repairs the
built files first. `wphx` looks for the other process on its own computer only,
so do not build one project folder in a container and outside of it at the same
time.

The transaction replaces the files in `build/` one at a time, so a program
that reads `build/wordpress/<slug>/` during a publish can see old and new files
together. The WordPress site of `wphx dev` does not read that folder: it runs a
complete copy of each committed generation (see [How the site gets each
published generation](#how-the-site-gets-each-published-generation)). A
WordPress that you point at `build/wordpress/<slug>/` yourself has no such
protection.

## Start in an existing folder

Use `wphx init plugin` or `wphx init theme` in the folder where the project
belongs. For example, in an existing `recipe-cards` directory, preview the
files and then create and build the plugin.

```sh
wphx init plugin --dry-run
wphx init plugin
wphx build
```

The ZIP is `dist/recipe-cards.zip`. To choose a name different from the
folder, give it after the kind. For example, `wphx init theme quiet-press`
creates a classic theme here and `wphx build` writes `dist/quiet-press.zip`.
Use `--project <folder>` to select an existing folder from elsewhere.
Use `wphx new plugin <name>` or `wphx new theme <name>` to make a new folder.

A collision with a file such as `README.md` or `package.json` stops the
command before it writes. An existing `.wphx/runtime/ide` also stops both
the preview and initialization because the editor updates that directory
automatically. The command keeps your VS Code settings. In an existing
`.gitignore`, it keeps the file permissions and replaces only the lines between one pair
of these markers.
Add the pair on separate lines with LF endings before you preview the change.

```text
# BEGIN wordpress-hx managed ignores
# END wordpress-hx managed ignores
```

The CLI avoids package names owned by Haxe and the SDK, including `haxe`,
`wordpress.hx` and `wordpresshx`. For a name such as
`wordpresshx-demo`, the entry point is `wordpresshx_site.demo.Site` and the
ZIP still uses `wordpresshx-demo`. If your folder already has VS Code settings,
the generated README shows which Haxe settings to merge into them.

Older versions let `wphx init [name]` and `wphx new site <name>` create a
site project whose ZIP held nothing to install. Existing projects still load.
If an old command used `plugin` or `theme` as the project name, that word
now chooses the kind. To name a plugin `plugin`, use `wphx init plugin plugin`.
Choose a plugin or theme explicitly until a complete site can be built.

## Project commands

Run commands from a directory at or below a generated `wordpress-hx.json`, or
pass `--project <path>`. The CLI discovers and strictly validates the project,
its self-digested exact lock, profile, package graph, HXML inputs, source and
asset discovery roots, public build environment, and ownership state before it
invokes a tool or writes an artifact.

`wphx --help` lists the commands, and `wphx <command> --help` shows what one
does and its options.

`wphx new plugin typed-news` makes a new plugin. All of its own code is:

```haxe
import wordpresshx.WordPress;

final class Site {
    public static final definition = WordPress.plugin();
}
```

It also writes an `import.hx` for the markup package and one for the editor
package, so that their modules start without import lines (see
[Project layout](#project-layout)), and an `AGENTS.md` that teaches a coding
agent the commands and the API (see
[Instructions for coding agents](#instructions-for-coding-agents-agentsmd)).

Haxe derives the slug, display name, description, text domain, PHP namespace,
WordPress/PHP requirements, version, author, license, and `Update URI: false`
(see [Updates and the Update URI header](#updates-and-the-update-uri-header))
from the authenticated project identity and exact profile. An inline typed
options object overrides only metadata that differs from convention. `check`
validates the complete private generation without writing; `build` publishes
three readable PHP files plus an installable plugin ZIP,
`dist/<slug>.zip` (see
[Installable plugin ZIP](#installable-plugin-zip)); and plain `dev` reuses the
same transaction through the managed Haxe compile server, starts an exact
WordPress 7.0/MariaDB development site, installs it on first use, and
activates the plugin ([The development WordPress
site](#the-development-wordpress-site)). No additional service declaration or maintained PHP, JavaScript,
WordPress JSON, Compose, or raw target segment is required. `dev
--services=none` is the explicit compile/watch-only opt-out. The CLI package
is not published; [build it from this checkout](#build-wphx-from-this-checkout).

The PHP namespace is the slug's words, each capitalized: `recipe-cards`
gives `Recipe\Cards`. A word that starts with a digit gets `P` in front
(`web-3` gives `Web\P3`). A PHP keyword, such as `echo`, `list` or `class`,
gets `_` after it, because PHP 7.4 does not accept it in a namespace:
`echo-press` gives `Echo_\Press` and `quiet-list` gives `Quiet\List_`. So do
`match` and `readonly`, which reflaxe.php refuses in the markup namespace.
The one-word slugs `self` and `parent` give `Self_` and `Parent_`, because
PHP 7.4 refuses `Self` and `Parent` as a whole namespace. To choose another
namespace, set `namespace` in `WordPress.plugin` or `WordPress.theme`; a
namespace that breaks these rules is a compile error
([`WPHX7019`](#wphx7019)).

A theme's namespace has `_Theme` after the last word: the theme `quiet-press`
gives `Quiet\Press_Theme`, and the plugin `quiet-press` `Quiet\Press`. A slug
has no `_`, so a theme and a plugin that both keep their default namespace
never share it. See
[A plugin and a theme of one slug](#a-plugin-and-a-theme-of-one-slug).

```bash
wphx setup
wphx build
wphx build --dry-run --json
wphx check
wphx test
wphx inspect project
wphx inspect inputs --json
wphx inspect build --json
wphx inspect --why .wphx/generated/effective-inputs.json --json
wphx doctor
wphx clean
```

`wphx test`, which a project's `npm test` runs, compiles the project's tests
with its source and runs them on the Haxe interpreter (`--interp`). The tests
are the classes in the test roots whose module name ends with `Test`, such as
`test/recipe/cards/KitchenTest.hx`. Each public static function without
parameters in them is one test; it passes when it returns and fails when it
throws. Tests run in class-name order, and in declaration order within a
class. The command prints `✓` or `✗` and the test's name for each test, then
`<n> passed, <m> failed`:

```text
✓ recipe.cards.KitchenTest.convertRoundsToWholeOunces
✗ recipe.cards.KitchenTest.cleanFooterKeepsSixtyCharactersWithoutEdgeSpaces (test/recipe/cards/KitchenTest.hx:24): expected 60, got 61
1 passed, 1 failed
test/recipe/cards/KitchenTest.hx:24: wphx WPHX2003 [test]: recipe.cards.KitchenTest.cleanFooterKeepsSixtyCharactersWithoutEdgeSpaces: expected 60, got 61
  fix: Fix the code or the test so that every test returns without throwing.
```

The line is that of the test's own statement that was running, also when a
helper such as `equal` threw. [Run the tests on PHP and JavaScript
too](#run-the-tests-on-php-and-javascript-too) describes `--targets`.

A failure exits with status 5, except that status 6 (`WPHX2001`) means that the
Haxe compiler, or PHP, could not start ([exit statuses](#exit-statuses)).

- `WPHX2003`: a test failed; no class has a test; a test ended the process,
  for example with `Sys.exit`, so the run stopped before its last line; a
  compile or a run of the tests took longer than 300 s, which each step has
  for itself; or the tests printed more than 64 MiB.
- `WPHX2002`: Haxe reported an error: a compile error, or an exception outside
  a test, such as in a static initializer. The message is Haxe's, and the
  diagnostic points at its first error's file, line and column (see
  [Diagnostics and source positions](#diagnostics-and-source-positions)).
- `WPHX2004`: a test root has no `*Test.hx` module, a module path is not a
  Haxe package and class name, or a test class is inside the markup package.

With `--json`, the result is the `test` stage's `stage-completed` reason or
the diagnostic, whose `errors` list each failed test with its file and line. The compile uses the same `WordPress.plugin` macros and markup
boundary as the build, so a test outside the markup package that calls it is a
compile error at the call. A test class cannot be inside the markup package,
because only reflaxe.php compiles that package (`WPHX2004`). Limits: tests
cannot use the editor package, and a test that reaches a WordPress function
fails (see [Externs in tests](#externs-in-tests)); there is no assertion
library. `packages/cli/scripts/test-wphx-test.py` checks each of these results
with a built `wphx`, after the quick-start check in CI.

#### Externs in tests

When the API lacks a function of WordPress, you declare it as a Haxe extern.
The tests run without WordPress, so the extern has no code there. Any
function of your source may call it: only a test that reaches the call fails, and the
other tests run, also those of rules in the same class. No `#if interp` is needed.

```haxe
package shop;

final class Cache {
	public static function key(id:Int):String {
		return 'shop_$id';
	}

	public static function forget(id:Int):Bool {
		return Native.delete_transient(key(id));
	}
}

@:phpGlobal private extern class Native {
	static function delete_transient(name:String):Bool;
}
```

A test of `Cache.key` passes. A test that calls `Cache.forget` fails:

```text
test/shop/CacheTest.hx:11: wphx WPHX2003 [test]: shop.CacheTest.forget: shop.Cache.Native.delete_transient (src/shop/Cache.hx:14) is an extern: its code is in WordPress or PHP, not in this test run. Move what you test into a function that does not use it, and try the extern in WordPress, such as with `wphx dev`.
```

- This holds for functions and constants of `@:phpGlobal` extern
  classes, for objects such as those of an extern `WP_Query`, whose message names the
  class, and for a class of yours that extends one. It holds on each target of
  `--targets`. On `php`, an extern that your PHP has, such as `strrev`, works.
- The test fails also when your code catches the error, as in
  `try Native.price(id) catch (_:haxe.Exception) 0`. Otherwise the test would pass for a
  reason that has nothing to do with your code. On `php`, only a `catch` in the project's own
  code counts, not one in a library. When a static field keeps the value that your code
  gives after such an error, only the first test that reaches the extern fails.
- PHP's own classes and functions in Haxe's `php` package, such as
  `php.NativeArray`, `php.Syntax` and `php.Global`, work on `php`. A test that
  reaches one on `interp` or `node` fails, and the message names it. Test such code with
  `wphx test --targets php`. `catch (error:php.Throwable)` catches nothing there: the test
  fails with the error that was thrown.
- On `node`, two kinds of extern are JavaScript's own and work: a class with the
  `@:native` name of a global of Node, such as `@:native("URL")`, and one with a
  module of Node, such as `@:jsRequire("node:path")`. But a class of yours cannot extend
  such a class. The tests load no other module: a test that
  reaches an npm package or a file of yours through `@:jsRequire` fails.
- Haxe checks each use of an extern as in a build, so a wrong argument is a
  compile error. Nobody checks the declaration itself against the PHP. On `interp` and
  `node`, the tests do not check your source for nulls, also not a class or a function
  with its own `@:nullSafety`; `wphx check` does.

Three uses of an extern still stop the whole run on `interp` and `node`. Put such
code between `#if !interp` or `#if !js` and `#end`, or write it in another way:

- The initial value of a static field, such as
  `static final folder = Native.WPINC;`, runs before the first test. The run stops
  also when your code catches the error, and the message names the extern. Read it in a
  function instead.
- A static field of an extern in a `case`, such as `case Limits.MOST:`, is a compile
  error. Compare it with `==` in an `if` instead.
- Reading a value of an `extern enum abstract` is a compile error that names it.

#### Run the tests on PHP and JavaScript too

A plain Haxe function, such as a check of a form, can serve a REST route as
PHP and the editor as JavaScript. The two languages, and the interpreter, do
not agree on everything:

| Haxe code | interpreter | PHP | JavaScript |
| --- | --- | --- | --- |
| `"🍜🍜".length` | 2 | 2 | 4 |
| `~/^\w+$/.match("café")`, and `\d` and `.` with such text | true | true | false |
| `2147483647 + 1`, with a value known only at run time | -2147483648 | 2147483648 | 2147483648 |
| `Std.string(0.1 + 0.2)` | 0.300000000000000044 | 0.3 | 0.30000000000000004 |
| the keys of a `Map<String, _>` | in no useful order | as they were set | as they were set |

`--targets` runs the same tests on each target that you name, in that order,
and fails when a test fails on one of them:

```sh
wphx test --targets interp,php,node
```

```text
test/shop/DishTest.hx:7: wphx WPHX2003 [test]: shop.DishTest.bowls passes on interp and php, but fails on node: expected 2, got 4
  fix: Fix the code or the test so that every test returns without throwing on each target.
```

- `interp` is the Haxe interpreter, and what `wphx test` uses without
  `--targets`.
- `php` is Haxe's own PHP compiler, which also compiles your hook callbacks,
  route handlers and loaders, run with the `php` on your PATH.
- `node` is Genes, which also compiles the editor package, run with Node. It
  needs the browser SDK, as a build with an editor package does (`WPHX3500`).
  Leave it out for a plugin without editor code.

Only what a test checks is compared: a rule whose test has no emoji passes on
each target. Name the inputs that matter to you.

A test that one target cannot run, such as one that calls `Sys`, which
JavaScript does not have, is a compile error there. Put it between `#if !js`
and `#end`; a test that is not there on a target is not a difference. `tr` and
`trn` give the English text on each target. No target has WordPress: a test
that calls `Posts`, `SiteInfo` or [an extern of WordPress](#externs-in-tests)
fails on each.

Tests are synchronous: the result of a test is known when its function
returns. A check inside a promise or a timer that runs later is not part of
the test. On Node, a promise that is already rejected when the last test
returns, and that nothing handles, fails the run (`WPHX2003`) with its reason, without naming
the test; an error in a timer is not seen.

It is not the default because it takes longer and needs PHP. On a busy laptop,
Recipe Cards' tests took about 2.3 s on the interpreter alone and 7.6 s on all
three: PHP adds about 2 s and Node about 4 s, nearly all of it for the compile.

What it does not cover: the markup package, which reflaxe.php compiles, and
which wraps whole numbers at 32 bits as the interpreter does; the bundler and
the browser, since Genes writes plain JavaScript here and TypeScript for the
editor; and another PHP version or `php.ini` than yours.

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

The last command, and the workflow that `enable` writes, run the `wphx` in the
project's `node_modules`. They need `@wordpress-hx/cli` as a dev dependency, so
they work only after that package is published; until then, run
`wphx generated-output check --json` with the linked `wphx`.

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
configuration. In `check`, dry-run and `build`, the Haxe CLI privately stages
its exact emission and blocks publication on syntax, formatter, WordPress
correctness/security, PHP-compatibility, static-analysis, duplicate-symbol,
classmap, or autoload failure. Successful publication includes the canonical
owned report at `build/wordpress/.wphx/php-quality.json`; its policy and file
hashes are bound to the generated-file manifest. Installed policy tampering
fails as `WPHX3400` before live bytes change. With `--json`, the
`stage-completed` event of `format-and-static-check` for a gate that passed
carries `policyDigest`, the report's `policy.sha256` (the digest of the pinned
policy files), and `reportDigest`, the SHA-256 of the report's bytes; in
`check` and dry runs, that is the report a build would publish. A `wphx dev`
build that leaves the gate for after its publish carries neither.

`wphx dev` blocks only on syntax and runs the rest of the gate after it
publishes. The full gate takes 15 to 45 s on a busy machine, and making every
save wait for it would make a one-line change cost that long:

- **A stored passing result for the same PHP:** it is reused, as below, and
  the generation carries the report.
- **Otherwise, before publishing:** each PHP file that differs from the live
  plugin (every PHP file when no plugin is live) must pass `php -l`. It runs
  with the same `php` on the PATH that runs the gate. A syntax error fails the
  build with `WPHX3400`, and nothing is published; so does a missing `php`,
  which the message names as such.
- **After publishing:** the full gate runs in the background on exactly the
  published PHP. Meanwhile the generation carries no PHP quality report, and
  its manifest names no PHP quality validator.
- **When the gate passes:** wphx stores its result (`WPHX3401`, severity
  `info`), so a later `wphx build` or `wphx check` of the same PHP reuses it
  instead of running the tools.
- **When the gate fails:** the dev site keeps running that PHP. wphx prints
  `WPHX3400` as a warning between two rules, with the tool's findings, and
  repeats it after each later build until a gate passes for newer PHP. It
  stores no result, so `wphx build` and `wphx check` run the gate and refuse
  that PHP.
- **When the gate does not finish:** if it runs past its time limit (see
  [The PHP quality cache and time limit](#the-php-quality-cache-and-time-limit)),
  if `php` cannot start, or if PHPStan stops by itself, for example at the
  memory limit that wphx gives it, there is no verdict. wphx prints `WPHX3402`
  as a warning, not as a finding, and runs the gate again after the next build.
- **When a newer publish replaces the PHP while a gate still runs:** wphx
  stops that run and its PHP processes (SIGTERM, then SIGKILL after 3 s). A
  stopped run, or one whose PHP is no longer live, stores nothing and reports
  nothing. Ctrl-C stops a running gate too. Apart from the gate's cache in
  `.wphx/runtime/php-quality`, a run keeps every temporary file, also those of
  the PHP tools, in one private directory that wphx removes when the run ends,
  however it ends.

So the dev site can run PHP that has not passed the full gate yet. Generated
PHP that fails it is a WordPressHx bug, except when your externs name PHP that
does not exist: that warning is `WPHX3404`, and says what to correct
([Functions of WordPress and of other
plugins](#functions-of-wordpress-and-of-other-plugins)). The failures that can break the site
are a syntax error, which the lint before publishing catches, and a duplicate
symbol or a class missing from the private autoloader, which the background
gate reports.
PHPStan, WPCS and PHP 7.4 compatibility findings do not stop a PHP 8 dev site.
A ZIP for release comes from `wphx build`, never from `dist/` during
`wphx dev`. `packages/cli/scripts/test-dev-php-quality.py` checks each case;
it seeds a real `php -l` syntax error and a real PHPStan finding into what
the tools check.

When a build or a background gate in `wphx dev` passes, wphx keeps the passing
result in `.wphx/runtime/php-quality-reuse.json`, which the managed
`.gitignore` already excludes. The record's key is made of:

- the path and SHA-256 of each file the gate checks, and of each `externPhp` file;
- the custom capabilities that the plugin declares, which the coding
  standards are told;
- the policy and Composer lock digests;
- the installed Composer tool graph (`vendor/composer/installed.json`);
- what the `php` on the `PATH` reports about itself: its binary, version, ini
  files, extensions and the directories it reads ini files from;
- the running wphx's JavaScript.

Asking `php` starts a PHP process, 55 to 80 ms on a busy machine, and
`wphx dev` needs the key for every build. So a wphx process asks once and
keeps the answer until one of these changes, each file and directory compared
by inode, size, modification time and change time:

- PATH, `PHPRC` or `PHP_INI_SCAN_DIR`;
- the PHP binary;
- its loaded and scanned ini files;
- the directories it reads ini files from.

An edit that keeps all four is not noticed, as with the tool checks of
`wphx dev` (below). `wphx build` and `wphx check` ask once per command, so
they always see the current PHP. When the `php` on the `PATH` is a wrapper or
a version manager's shim rather than the binary itself, wphx asks before
every build, since such a script can start another PHP without changing.
`packages/cli/scripts/test-dev-php-probe.py` counts the questions.

A later `build`, `check`, dry run or development generation with the same key
validates the stored receipt again and prints
`✓ format-and-static-check: reused the last passing PHP quality result (same generated PHP, policy, tools, PHP and wphx)`
instead of running the PHP tools; with `--json`, the stage's `reason` says the
same. Any other key, or a missing, unreadable or malformed record, runs the
gate. A failing run stores nothing, and `check` and dry runs never write the
record. So the first build of `wphx dev` after `wphx build` does not run the
PHP tools again (for Recipe Cards they took 13 to 23 s on a loaded macOS
host), and neither does any rebuild whose generated PHP is unchanged.
`packages/cli/scripts/test-php-quality-reuse.py` checks these cases.

wphx trusts the record as it trusts the project's other files: whoever can
write it can also change the Haxe code, macros included, that the build runs.
The key records the tools' versions, not the contents of `vendor/`, so an edit
inside `vendor/` that keeps `installed.json` is not noticed. To run the PHP
tools again anyway, delete `.wphx/runtime/php-quality-reuse.json`;
`wphx clean` keeps it.

#### The PHP quality cache and time limit

When the gate runs its tools, PHPStan takes most of the time, and on a cold
start most of PHPStan's time goes to parsing the 5.5 MB WordPress stubs and
compiling its configuration. PHPStan keeps both in its temporary directory.
`wphx build` used the system's temporary directory, which kept them warm
between builds when nothing cleared it; but each background gate of
`wphx dev` gave PHPStan a new temporary directory, so it always started cold.
So `wphx build` and the background gate of `wphx dev` now keep PHPStan's
temporary directory in the project, in `.wphx/runtime/php-quality`. The
managed `.gitignore` already excludes `.wphx/runtime/`. `wphx check` and
`wphx build --dry-run` write nothing in the project, so they run the gate
without it, as before.

The directory holds:

- `stage/`: a copy of the plugin files that PHPStan checks. PHPStan keeps
  caches per analysed file, keyed by the file's path and never pruned, so the
  copy has a fixed path and the cache does not grow with each run. The other
  tools check the plugin where wphx stages it.
- `phpstan-<policy>/`: PHPStan's temporary directory, with the parsed stubs,
  the compiled configuration, and PHPStan's caches of each plugin file's
  symbols and documentation types, which it checks against the file's
  content. `<policy>` is the start of the policy digest. A wphx with another
  policy never reads the directory, and the gate removes it.
- `phpstan-autoload.php`: the file through which the public analysis finds
  the private runtime classes. PHPStan keys its compiled configuration by
  this file's path, so it has a fixed path too. It also keys it by the whole
  environment: where PHP loads Xdebug, PHPStan restarts itself without it
  with settings that change on each run, so it compiles its configuration
  again each time, while the parsed stubs stay cached.
- `lock`: only one run uses the cache at a time.

PHPStan still analyses every file each time, exactly as before: the same
command, given files and `--debug`, so it keeps no result cache. Its result
cache would let it analyse only the changed files and the files that it
records as using them, but it does not record every use (a callable named
in a string, a file that a `require` names, a global constant), so a cached
result could pass PHP that fails without it. Measured on the first-vertical
example, it saved nothing when the gate runs anyway: with a warm cache, a
changed file took about as long with it as without it.

PHPStan time for the first-vertical example (Recipe Cards, then with 11 public and 23
private PHP files), on a busy macOS host at load average 18 to 30:

| time | cold temporary directory | warm |
| --- | --- | --- |
| PHPStan (public and private analysis) | 28 s | 8 to 11 s |
| the whole gate | 37 to 45 s | 17 to 21 s |

A warm run took as long with the project's cache as with a warm system
temporary directory. The seconds follow the load: an earlier cold run at
load 36 took 107 s for PHPStan and 130 s for the whole gate. So a background gate of `wphx dev` now costs a warm
run after its first one in the project. A new project's first run is cold.

The cache never decides a verdict:

- It holds no results: only PHPStan's parsed stubs, compiled configuration
  and per-file caches, which PHPStan uses only for the same file content,
  configuration, PHPStan version, PHP version and stubs.
- A failing analysis that used the cache runs once more without it, on the
  plugin where wphx staged it, and that verdict counts. When that run
  passes, the cache was wrong (for example a damaged compiled configuration,
  for which PHPStan exits as for a finding), and the gate replaces it. A
  real finding costs a second analysis, a cold one in `wphx dev`.
- A run locks the cache. The PHP tools that it starts keep the lock until
  they end, also when they outlive the run. Another run waits up to 10 s for
  the lock, then runs without the cache. So delete the directory only while
  no wphx command runs in the project.
- When the cache cannot be used (its path holds `%`, which PHPStan's
  configuration reads as a parameter, or a file in it cannot be written or
  removed), the run goes on without it and prints nothing about it.

wphx trusts the cache as it trusts the reuse record: PHPStan runs PHP files
from it. To start from an empty cache, delete `.wphx/runtime/php-quality`.
The next run of the tools makes it again; `wphx clean` keeps it.
`scripts/php-quality/test-cache.py` checks that the verdict with the cache is
the verdict without it, among others for changes that make a file that did
not change itself fail, through a class, a private class and a string
callable, and for a damaged, locked, unwritable or foreign cache.

The gate may run for 600 s. A whole cold gate of the first-vertical example
took 130 s on this host at load 36; the earlier limit of 120 s stopped such
runs. To
allow another time, set `WPHX_PHP_QUALITY_TIMEOUT` to a whole number of
seconds from 1 to 86400, for example `WPHX_PHP_QUALITY_TIMEOUT=1200 wphx build`
on a busy CI runner. A run past the limit is stopped and gives no verdict,
which is not a finding about the PHP. `wphx build` and `wphx check` then fail
with `WPHX3402` (exit 6) and publish nothing; `wphx dev` prints `WPHX3402` as a
warning and runs the gate again after the next build. The message names the
limit and the variable. When PHPStan stops without a verdict, for example
because it needs more than the 768M of memory that wphx allows it, the result
is the same, and the message says why. An author cannot change that limit:
report the message at https://github.com/fullofcaffeine/wordpresshx/issues. An invalid value fails with `WPHX3403` (exit 2),
also when the build would reuse a stored result. When
the limit stops the gate of `wphx build` or `wphx check`, wphx stops
`run.php`, but the PHP tool that `run.php` was running at that moment goes on
until it ends. `packages/cli/scripts/test-dev-php-quality-timeout.py` checks
the time limit in `wphx dev` and in `wphx build`.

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
compile/watch-only form, and `wphx dev --fresh` replaces the kept WordPress
site with a new, empty one.

A new file-system subscription does not report changes at once. On macOS,
Node watches all directories through one FSEvents stream, and each new
subscription restarts that stream after the call returns. Until the stream
runs again, a save raises no event at all. The gap is usually a few
milliseconds (up to about 70 ms measured on a loaded Mac), but under heavy
load a save made about a second after `watch-ready` was lost. So whenever
`wphx dev` changes its subscriptions after a file event or a build, it writes
a file in a private temporary directory that it also watches, until that
subscription reports the write.
Then it reads its inputs again, and builds a change it finds there as if the
watcher had reported it. `watch-ready` comes only after that check, so a save
made after it is built: the watcher reports it, or the next such read finds
it. If the check cannot run, or sees no event within 10 s, `wphx dev` warns
(`WPHX2100`) and goes on. `packages/cli/scripts/test-dev-watch-start.py`
checks this with a stand-in for `fs.watch` whose gap lasts 5 s.

A subscription that reports events can still lose some later. On macOS,
Node gets file events from fseventsd, which serves every process of the
machine; on a Mac at load average 30 to 40 it reported single writes into a
directory watched for minutes 1.6 to 19.5 s late, or not within 60 s, and
libuv drops its notice that events were lost. So `wphx dev` also compares the
size, times and inode of each input file and watched directory every half
second. When no read of the inputs has covered a change by the next
comparison, `wphx dev` reads them, subscribes to new directories, and builds
them if they differ from the inputs of its last build: a lost save is
usually built about a second later. An event about an input file whose bytes
are those that the last successful read saw is not reported again.
`test-dev-watch-start.py` checks this with a stand-in for `fs.watch` that
drops every event of the source folder and reports a save's event only after
the save was built.

After each rebuild, `wphx dev` compares what it built with the live
generation (whose bytes it first checks against the manifest):

- **Same plugin files, ZIP, plan, emission record and source maps.** This is
  the usual result of a comment or whitespace change. `wphx dev` writes nothing and
  asks for no reload. It still reports `build-published`, with the reason
  `unchanged` and the live manifest digest.
- **Same plugin files, but another plan, emission record or source map.** For
  example, an added comment line moves the source positions that the plan and
  the source maps record.
  `wphx dev` publishes, so diagnostics and source correlation keep the right
  positions, but it asks for no reload, because WordPress would load the
  same files.
- **Other plugin files.** `wphx dev` publishes, gives its WordPress site a
  copy of the new generation ([How the site gets each published
  generation](#how-the-site-gets-each-published-generation)), and asks its
  services to reload, as before.

After an `unchanged` rebuild, the files that record a build's inputs rather
than its output still describe the generation `wphx dev` last published:

- `build/wordpress/.wphx/effective-inputs.json`, with the source fingerprint;
- `dist/wordpress-hx-build.json`, the reproducibility report beside the ZIP;
- `build/wordpress/.wphx/php-quality.json`, the PHP quality report;
- the ownership manifest `build/wordpress/_GeneratedFiles.json`.

The next publish rewrites them, and so does `wphx build`. `wphx build` and the
first build of `wphx dev` always publish; `wphx check` never does.
`packages/cli/scripts/test-dev-unchanged-publish.py` checks the three cases.

A save that changes only the text of `//` comments, and adds or removes no
line break, in Haxe files without inline markup or type parameters, is not
compiled at all. Haxe's lexer drops that text before parsing, so every
compile would read the same tokens at the same lines and columns, and the
live generation is already what the build would publish. This holds in
plugins with blocks and server markup too: the editor (Genes) and markup
(reflaxe.php) compiles and the editor bundle publish nothing that depends on
more than those tokens. `wphx dev` still checks its tools and the published
files (`WPHX1200`), and that the live generation is still the one it
published (after a `wphx clean` or `wphx build` from another terminal it
builds as usual). It then reports `build-published` with the reason
`unchanged` and the detail `comments-only`, and asks for no reload. On a
small plugin that takes about 0.2 s, most of it the 100 ms that `wphx dev`
waits for more saves. In Recipe Cards (`examples/first-vertical`), whose
builds compile a block script and markup and take 15–30 s on a busy
machine, a comment saved in one of the files that qualify (below) takes
about 0.3 s too.

Which files: a Haxe file in a source or test root qualifies when, outside
strings, regular expressions and comments, no `<` is followed by a letter,
`_`, `$`, `:`, `/` or `>`, and its text holds no `</>`. Where inline markup
starts is up to Haxe's parser, and in markup `//` is text, so a file that
could hold markup is never read for comments; type parameters such as
`Array<Int>` look the same, so they count too. Block views and markup
functions, and most files with generic types, therefore stand for their
bytes: a comment saved there is built like any other change. In Recipe
Cards, `Site.hx`, `Recipe.hx`, `LatestRecipes.hx`, `CardSettings.hx`, both
`import.hx` files and `SiteTest.hx` qualify; the block views, the markup
functions, `Kitchen.hx` and `KitchenTest.hx` do not.

`wphx dev` also builds the save when:

- it changes a block or doc comment (`/* */`, `/** */`): a block comment
  can sit inside a line, and a doc comment can reach the generated PHP;
- it changes a `.hxx` file, or a Haxe file the comment scan cannot read: a
  `#` directive such as `#line`, a number that a letter follows right away
  (`1else`), a line break made of a lone `\r`, or a character outside
  ASCII outside strings and comments. Such a file stands for its bytes;
- the project has a macro of its own (the `macro` keyword, `@:build`,
  `@:autoBuild`, `@:genericBuild`, `MacroType`), markup that imports a
  file (`{import "file"}`, which makes that file's text, comments included,
  part of the markup), a string that the markup parser reads
  (`@:markup "..."`, `BrowserHxx.lower("...")`, whose escapes could spell
  an import or a macro), or a file that holds bytes that are not UTF-8, or
  `#if`, which could hide a macro: then every save is built;
- a compile of the project could run a Haxe other than 4.3.7, whose lexer the
  comment scan was compared with: the project lock or the project's `.haxerc`
  names another version, or so does the `.haxerc` of the SDK's `packages/hxx`
  (markup compile) or `packages/gutenberg` (editor compile). Then every save is
  built;
- it is the first save after a failed build.

A change of any Haxe pin of the SDK (`packages/cli/.haxerc`,
`packages/hxx/.haxerc`, `packages/gutenberg/.haxerc`, and the `.haxerc` that
`wphx` writes into projects) must audit the comment scan (`HaxeLineComments`)
again against the new Haxe's lexer and parser (`src/syntax/lexer.ml`,
`parser.ml`). `HaxeLineComments.AUDITED_HAXE` names the version that was
compared. Until somebody changes it, a test fails for a `wphx` that is built
with another Haxe, and `wphx dev` builds every save of a project with one.

One limit: the typing compile runs in the project root, which Haxe searches
for modules, so a macro module outside the source and test roots is not
seen by this rule (nor watched by `wphx dev`). Another known risk: the rule
finds a macro by the words in the project's own text, so a macro of a
third-party library that a project reaches without them (for example a
library interface with `@:autoBuild` that a project class implements), and
that reads raw source text, would not be detected.

`packages/cli/scripts/test-dev-comment-saves.py` checks each kind of save
against a cold `wphx build`, and `packages/cli/scripts/test-warm-editor.py
--dev` checks comment saves in Recipe Cards, in files with and without
markup.

`wphx dev` sends its requests to the compile server (typing, the settings
check and the private PHP compile) with the Haxe binary itself when `haxe` on
PATH is the Lix shim installed by npm, a link to Lix's `haxeshim.js`. The
shim is a Node program, and starting it costs about 0.3 s for each request on
a busy machine. wphx finds the binary the way the shim does: the nearest
`.haxerc`, then `versions/<version>/haxe` below `HAXE_ROOT`, `HAXESHIM_ROOT`
or `~/haxe`. It uses that binary only when it reports the Haxe version of the
project lock. Builds are the same either way. Otherwise the requests start
`haxe` from PATH, and `wphx dev` says why once per session:

- When `haxe` is a script that starts the shim, as pnpm installs Lix, and as
  npm does on Windows with its `.cmd` and shell wrappers, `wphx dev` prints
  one information line (`WPHX2103`, severity `info`). Each request then
  starts the shim.
- When the binary that `.haxerc` names is missing or reports another version,
  `wphx dev` prints a warning (`WPHX2100`).

A `haxe` that is not the Lix shim, such as a Haxe installed without Lix, is
used as it is, with no message. `packages/cli/scripts/test-haxe-client.py`
checks the three cases. In every step of
`packages/cli/scripts/test-warm-server.py`, no request may go through `haxe`
on PATH.

`wphx dev` also sends a plugin's editor compiles, the Genes compiles of its
block script and editor extensions script, to compile servers. Their
compile-time API, plans, `block.json` folder and TSX output stay in the
session's private directory, so each server keeps its cache and a save types again only the project's modules. These requests
go through the Lix shim (`haxe` next to `lix` on PATH), because the shim reads
`-lib genes-ts` and `-lib tink_hxx` from the browser SDK's `haxe_libraries`
exactly as a direct editor compile does; each costs one shim start. The shim
adds `--haxe-version` to such a request, which only a server started through
the shim reads, so the editor compiles use the server only when `haxe` on PATH
is the Lix shim (or a script that starts it) and the browser SDK's `.haxerc`
names the Haxe version of the project lock; otherwise they run directly, as in
`wphx build`.
When such a server stops answering, the build runs its compile directly. `packages/cli/scripts/test-warm-editor.py --dev` runs `wphx dev` on
Recipe Cards and compares the published plugin and ZIP with a cold
`wphx build` after each edit.

`wphx dev` does not run webpack again when a save leaves the editor script's
generated TSX, the bundler, and every other file that webpack read as they
were, which is so for most saves of server code, styles and assets. It then
uses the last bundle, and the `asset-build` stage says
`reused the last bundle of editor/editor.js (same generated TSX, bundler and files read)`.
The bundle is kept in memory until the compile server stops; `wphx build` and
`wphx check` always run webpack. The [architecture
page](../../docs/architecture/build-and-dev-loop.md#using-the-last-editor-bundle-again)
lists what is compared, and `packages/cli/scripts/test-dev-bundle-reuse.py`
checks it against cold builds.

A compile server can also return a wrong result while it still answers. A Haxe
4.3.7 server whose working directory was removed answers every later request
with status 0 and no output, and the settings check and the private PHP
compile run in empty folders of the server's private directory. `wphx dev`
does not trust such a server:

- When the private directory was removed or changed, the build compiles
  directly and drops the server (warning `WPHX2100`); the next build starts a
  new one.
- When the server's typing compile writes no plugin plan although the live
  generation has a plugin (its `.wphx/plugin-plan.json`) or the session's
  last typing compile wrote one, `wphx dev` compiles directly before it
  publishes anything. If the direct compile writes a plan, the server was
  wrong: `wphx dev` warns (`WPHX2104`), builds directly and drops the
  server. If the direct compile writes none either, the plugin was removed:
  `wphx dev` publishes that, and still drops the server (`WPHX2100`),
  because its answer never showed that it compiled. A project without a
  plugin is never published over a live plugin on the server's word alone.
- When the server of another kind of compile (the settings check, the private
  PHP or an editor script) answers without the output of that compile,
  `wphx dev` warns (`WPHX2104`), stops that server and runs the same compile
  directly in the same build. When the server died, the same happens with
  `WPHX2100`. The next build starts a new server for that kind.
- When the server reports a typing error, `wphx dev` shows it at once and
  checks it with a direct compile in the background. The check reads the
  project and writes to a new temporary directory. If it also fails,
  nothing more is printed. A new build cancels the check. If a repair is
  still present when the check finishes, `wphx dev` ignores the stale result.
  If the check passes and the inputs still match, `wphx dev` builds directly.
  A repair undone during the check can leave the original error in place.
  If the direct build sees that error, it reports it and keeps the server.
  Only if typing succeeds again and the inputs still match does `wphx dev`
  warn (`WPHX2104`) and drop the server. Both compiles read live files, so
  changes undone between input comparisons can still escape detection.

`packages/cli/scripts/test-warm-server.py` makes the server's typing folder
read-only (its typing compile then fails with an error the source does not
have), removes the server's working directory (once alone, once with
`WordPress.plugin` in the same save), then its private directory, and
requires each of those builds to publish what a cold `wphx build` publishes
and the build after it to start a new server; after each real typing error
it waits for the background check, which must keep the server.
`packages/cli/scripts/test-dev-request-servers.py` does the same for the
servers of the other compiles, and checks a slow start of one, Ctrl-C
during it, and a signal that ends no step of the build.

Before every build, wphx runs the checks of `wphx doctor`: `haxe` and `lix` on
PATH must report the versions of the project lock, `npm` must be there (outside
the [supported range](#node-and-npm-versions) it only gives a warning), and the
published files must still be the bytes wphx owns. Each of those three tools is a Node
program when installed with npm, so starting them costs 0.6 to 1.1 s on a
busy machine. `wphx dev` checks the tool versions for its first build and
keeps a passing result for the session. It checks them again only after a
change to what they depend on:

- the project lock;
- the `.haxerc` that the Lix shim reads (the nearest one at or above the
  directory `wphx dev` runs in);
- PATH;
- the path, real path, size or modification time of the `haxe`, `npm` or
  `lix` that PATH finds first, so a reinstalled tool counts.

A failing result is never kept. The owned-file check still runs before every
build. `wphx build`, `check` and `doctor` check once per command, as before.
`packages/cli/scripts/test-dev-doctor.py` counts the `--version` calls.

External service trees are owned as one unit: POSIX
uses an SDK sentinel and process group, while Windows uses a native
adapter with a private hidden console that assigns the still-suspended service
to a kill-on-close Job Object before user code starts. Only the CI test for
Windows builds that adapter: `wphx` does not contain it, because it does not
build projects on Windows outside WSL 2 yet. Graceful shutdown is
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
no-op. It mounts read-only a private directory of complete copies of that
tree, the live generation and the recently replaced ones, with the same modes ([How the site
gets each published
generation](#how-the-site-gets-each-published-generation)), mounts the
generated development MU adapter as a private read-only directory, and gives
the adapter's secret-free source the same container-readable modes. Runtime URLs and the reload capability
remain environment-only; private Compose/bootstrap files remain `0600`. The
provider installs the site privately on first use, activates the plugin on
every start, and exposes readiness only after the plugin is active. A
generated healthcheck also gates the installer on the complete pinned-image
core and MU-adapter file set, the main file of the live plugin copy, and on a
`wp-config.php` that ends with
its `wp-settings.php` require (the image writes that file after copying
WordPress), so process creation alone is never treated as distribution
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

Use `--json` for canonical JSONL lifecycle events and closed diagnostics. Each
event matches [`schemas/cli-event.schema.json`](../../schemas/cli-event.schema.json),
whose objects are closed: an event has no field that the schema does not list,
and each value has the listed type. Its `allOf` rules say which payload fields
an event always has: `build-published`, for example, always has `generation`
and `manifestDigest`. Other listed fields can be missing. `validate_cli_event` and
`validate_cli_run` in `scripts/project-cli/test-contract.py` check one event
against the schema and the path rules of [Diagnostics and source
positions](#diagnostics-and-source-positions), and one whole run for its order
and exit status: published generations count 1, 2, 3, and so on, a failed
rebuild keeps the generation that was published last, and a page is reloaded
only for a service that is ready. Every event of a real `wphx check`, `build`, `test` or `dev`
run is checked this way where it is read by `Runtime.command` and `DevSession`
in `scripts/scaffold/test-plugin-production.py` (which the scaffold, plugin,
Recipe Cards, hook and lifecycle checks share; `dev` with and without the
WordPress site), the `Session` of `test-warm-server.py` (the `wphx dev
--services=none` checks, event by event), `test-wphx-test.py`,
`test-diagnostic-positions.py`, `test-dev-php-quality-timeout.py`,
`scripts/examples/test-node-range.py`, `scripts/scaffold/test-production.py`,
and the `scripts/project-cli` and `scripts/dev-loop` production tests. Human
errors include a stable `WPHXnnnn` code, failing stage, safe project-relative
path when one is available, and an actionable remediation. Runtime secrets are
neither read into the effective graph nor serialized into diagnostics. When a
development service is ready, human output prints its address, for example
`✓ wordpress ready at http://127.0.0.1:8888/`; the port is 8888 or the next
free one. For the WordPress site that `wphx dev` installs for a plugin, the
next three lines give its admin login:

```text
✓ wordpress ready at http://127.0.0.1:8888/
  log in at http://127.0.0.1:8888/wp-admin/
  user: wordpresshx_admin
  password: 3f0c…(64 hexadecimal characters)
```

The `service-ready` JSON event carries the same values as
`adminLogin: {url, user, password}`. Each start of the same site prints the
same password ([The development WordPress
site](#the-development-wordpress-site)).

### The development WordPress site

The site that `wphx dev` installs for a plugin belongs to the project
directory, and a stop keeps it:

- **Content.** Ctrl-C stops the site's containers and removes its network,
  and keeps its three Docker volumes: the database, `wp-content` (uploads,
  and plugins and themes installed in wp-admin) and the WordPress files. The
  next `wphx dev` in the same directory starts the same site, with its posts,
  uploads and settings.
- **Address.** The site keeps the port it got when it was created (8888, or
  the next free one), so its address stays the same and a browser that was
  logged in stays logged in. If that port is taken at a later start, the
  site moves to the next free port: WordPress names its login cookie after
  the address, so browsers log in again, and links to uploads that posts
  store with the old address break.
- **Password.** The admin password is 32 bytes from Node's cryptographic
  random generator, written as hexadecimal. wphx makes it when it creates the
  site and keeps it, with the site's two database passwords and its port, in
  `.wphx/runtime/<site>.site.json` (mode `0600`), where `<site>` is the
  site's Docker Compose project, `wphx-<project ID>-<12 hexadecimal
  characters>-wordpress`, with the first 24 characters of the project ID. The `.gitignore` that `wphx new` writes keeps
  `.wphx/runtime/` out of Git. If the password was changed in wp-admin, the
  installer sets it back to the printed one; it stops when the admin user is
  missing. The passwords are not written to the Compose or bootstrap files:
  `docker compose` gets them in its environment and passes them to the
  site's containers, so anyone who can use Docker on the machine can read
  them with `docker inspect` while the site runs. The site listens on
  127.0.0.1 only. The admin password is printed so that the developer who
  started `wphx dev` can log in; anything that records the output, such as a
  CI log, records it too. The database passwords are not printed.
- **Lost passwords.** MariaDB keeps the passwords that it was first started
  with, so the site cannot start without `.site.json`. When that file is
  missing or unreadable (for example after `git clean -fdX`) and the site's
  volumes exist, `wphx dev` reports `WPHX2334` and deletes nothing: restore
  the file, or run `wphx dev --fresh`.
- **Starting over.** `wphx dev --fresh` deletes the site's containers,
  volumes and passwords, then installs a new site with a new admin password.
  If that start fails, for example because Docker is not running, the next
  attempt in the same session still starts over. `--fresh` applies only to
  the site that wphx installs for a plugin, and cannot be combined with
  `--services=none`.
- **Deleting a site.** `wphx dev` has no option that deletes a site without
  starting a new one. Before you move or remove a project directory (a moved
  project gets a new site), run `docker compose --project-name <site> down
  --volumes`; `docker volume ls --filter label=dev.wordpresshx.owned=true`
  lists the volumes of every kept site. The WordPress files volume is named
  after the pinned WordPress image. A wphx that pins another image starts the
  site from that image's files with the same database and `wp-content`
  (wp-admin may then ask to update the database, and browsers log in again),
  and the volume of the old image's files stays until `--fresh` or that
  command removes it. A wphx that pins an older MariaDB than the one that
  created the database may not start the site; use `--fresh` then.
- **One `wphx dev` per site.** A lock file next to `.site.json` names the
  process that runs the site. A second `wphx dev` in the same directory
  reports `WPHX2333` and starts no WordPress; its builds and watching still
  run, and it tries again after each rebuild, so it takes over the site
  once the first one has stopped. A lock left by a `wphx dev` that was killed
  does not stop the next start. If another program has since taken that
  process ID, `WPHX2333` names the lock file to delete.

A site declared with `Dev.wordpress()`, which wphx does not install, is not
kept: it starts empty, with a new database password unless you set
`WP_DB_PASSWORD`, and Ctrl-C deletes it with its volumes.

### How the site gets each published generation

A publish replaces the files of `build/wordpress/<slug>/` one at a time. If
WordPress read that folder, a request that arrived during a publish could load
old and new files together: an old main file that requires a helper that is
already new, or a new `block.json` with an old render file. The result would be
a fatal error or a wrong page for whoever refreshes at that moment.

So the site never reads `build/wordpress/<slug>/`. After the ownership
transaction has committed, and before it asks the browser to reload, `wphx dev`
copies the plugin folder to `.wphx/runtime/<site>.plugin/g-<digest>/`, a folder
that it never changes afterwards. The digest covers the path and the bytes of
each file. The copy has two things more than the plugin: a source map beside
each script that has one and a comment in the script that names it, for the [browser's
developer tools](#the-haxe-line-of-an-error-in-the-browser). Then it writes the name of the copy to
`.wphx/runtime/<site>.plugin/current`, and replaces that file with one rename.
The site's containers see `.wphx/runtime/<site>.plugin/` read-only at
`/opt/wordpresshx/plugin`. In the container, `wp-content/plugins/<slug>` is a
symbolic link. Before WordPress loads plugins, the reload mu-plugin points the
link at the copy that `current` names. Requests change the link one at a time,
under a lock (`wp-content/plugins/.<slug>.lock`), and each reads `current`
again while it holds the lock, so a request that read an older name cannot
point the link back. PHP resolves the link once for each request, so each
request loads all plugin files from one copy:

- **One generation per request.** The PHP that a request loads with `include`
  or `require`, and the files it opens through `__DIR__` or `__FILE__`, come
  from the whole previous generation or the whole new one, never a mix. A
  path built from `WP_PLUGIN_DIR` (`WP_PLUGIN_DIR . '/<slug>/...'`) goes
  through the link again, so a `file_exists()` or a file read on it can see a
  copy that became live after the request started.
- **A failed copy changes nothing.** If the copy fails, for example because the
  disk is full, `current` still names the previous copy and the site runs it.
  `wphx dev` reports `WPHX2335` and does not ask the browser to reload. It
  tries again after its next build, also a build that leaves the plugin's
  files as they were, so after you fix the cause, save a change. Saving a file
  without a change starts no build.
- **A linked plugin.** WordPress supports plugins whose folder is a symbolic
  link: it records where the link points (`$wp_plugin_paths`), so
  `plugin_basename()`, `plugins_url()` and activation hooks give
  `<slug>/<slug>.php` and `/wp-content/plugins/<slug>/...`, and Apache serves
  the plugin's scripts and styles through the link. Generated WordPressHx code
  is not affected by the differences below: it requires its files relative to
  `__DIR__`, and passes `__DIR__`-based paths only to WordPress functions that
  map them back (`register_block_type()`, `plugins_url()`,
  `register_activation_hook()` and the like).
- **What differs from an installed plugin.** Hand-written PHP in the plugin, or
  code that inspects it, can notice:
  - `__FILE__` and `__DIR__` are `/opt/wordpresshx/plugin/g-<digest>/...`,
    outside `WP_PLUGIN_DIR`, and change with every publish;
  - `basename(__DIR__)` in the main file is `g-<digest>`, not the slug;
  - `dirname(__DIR__)` in the main file is not the plugins folder, so a path
    such as `__DIR__ . '/../other-plugin'` does not exist;
  - a URL made with `str_replace(WP_CONTENT_DIR, WP_CONTENT_URL, __DIR__)` is
    wrong;
  - an absolute path stored in an option, a transient or the arguments of a
    cron event stops working when its copy is removed (see "Old copies" below);
  - `debug.log`, stack traces and Xdebug path mappings show the copy's path,
    which changes with every publish;
  - Delete in wp-admin's plugin list fails, because the copies are mounted
    read-only.
- **PHP's caches.** For each request, the mu-plugin also clears PHP's path
  cache and sets `opcache.revalidate_path`. Without them, PHP would keep using
  an older copy: each Apache worker for up to two minutes, and opcache's
  compiled main file until that copy is removed, after which loading the
  plugin fails. Opcache keeps the compiled files of each copy until it is
  full; after that, newer copies run without it, which is correct but slower.
  The image's opcache holds about 7,900 files and WordPress uses several
  hundred of them, so a plugin whose requests load 100 PHP files fills it
  after about 70 publishes that change the plugin. Restart `wphx dev` to
  empty it.
- **Old copies.** A replaced copy stays for at least a minute, so that a
  request that still runs on it can finish: the first publish after that
  minute removes it, and so does Ctrl-C, which removes
  `.wphx/runtime/<site>.plugin/` after the containers stop. A request that
  runs longer, for example one paused in a debugger, can fail to load a file
  of its removed copy. A copy loses its name before its removal starts, so a
  removal that fails leaves no partial copy that a later publish would reuse;
  the next publish tries the removal again.
- **Why the link is in the container.** Docker Desktop's file sharing shows a
  replaced file at once, but it keeps showing a replaced symbolic link of the
  host until something lists the folder again. So `current` is a file, and
  the link is made in the container.
- **Sites from an earlier wphx.** An earlier wphx mounted the plugin folder
  into a kept site, and Docker left an empty `wp-content/plugins/<slug>` folder
  in the site's `wp-content` volume. The mu-plugin replaces that empty folder
  with the link. If the folder holds files, the installer stops and names it.
- **Going back to an earlier wphx.** The site's `wp-content` volume now holds
  the link `wp-content/plugins/<slug>`, which points into `/opt/wordpresshx/`.
  An earlier wphx mounts the plugin folder at that path and will probably fail
  to start the site. Start it with `wphx dev --fresh`, which deletes the
  site.

`packages/cli/scripts/test-dev-plugin-generations.py` checks this. It runs the
copy code of `wphx dev` and the real mu-plugin, and serves requests without
pause from the pinned WordPress image with its own Apache, PHP and opcache
settings and the mounts that `wphx dev` uses. The test plugin writes the
generation into its main file, a file that the main file requires, a helper
whose file name changes, a render file that a request loads late, and a JSON
file that a request reads late, as WordPress reads `block.json`. Each response
must name one generation in all five files. Each published generation must
reach every request that starts 2 s after the copy. A copy that fails while it
reads the plugin, while it writes the copy, or while it replaces `current`
must leave the previous generation live and nothing behind; a removal that
fails must not fail the publish; and Apache must serve the plugin's files
through the link. The test does not make a copy fail halfway through writing
its files. When the site instead read a folder whose files the ownership
transaction replaced one at a time, more than half of the requests made during
the publishes mixed two generations or failed to load a file.
`scripts/scaffold/test-plugin-production.py` checks the mounts, the link, a
publish, and a copy that fails (`WPHX2335`, no reload) and succeeds after the
next build, on real WordPress 7.0. Not tested: Windows hosts, a request that
runs longer than a minute while new generations are published, and a kept
site whose `wp-content/plugins/<slug>` holds files.

`scripts/scaffold/test-plugin-production.py` checks this with WordPress 7.0
and MariaDB in Docker. With port 8888 taken, a first session gets another
port, logs in with the printed password, and publishes a post and uploads a
file through the REST API; the stored passwords are in neither the Compose
nor the bootstrap file, and the database passwords are not printed. After
Ctrl-C the containers and network are gone and the volumes remain. Without
`.site.json`, `wphx dev` reports `WPHX2334` and the volumes remain. With a
killed session's lock and Compose file left in place, a restart (8888 free
again) gets the same port and password, keeps the first browser logged in,
and serves the post and the file; a second `wphx dev` in the project gets
`WPHX2333` while the site keeps running. `wphx dev --fresh` prints a new
password, refuses the old one, and finds neither the post nor the file. Every
JSON event of these sessions, `service-ready` with `adminLogin` included, is
checked against `schemas/cli-event.schema.json`.
Not tested: setting a changed password back, a `--fresh` start that is tried
again after a failure, and a change of the pinned WordPress or MariaDB image.

### Stopping `wphx dev`

- **Ctrl-C, SIGTERM, or closing the terminal.** `wphx dev` stops its
  services (each service's whole process tree; for the WordPress site,
  `docker compose down`, which keeps a kept site's volumes) and, at the same
  time, its compile servers. It removes their lease
  (`.wphx/runtime/compiler-server.json`) and its temporary directories. It
  exits 130 after Ctrl-C (SIGINT, or Ctrl-Break on Windows), 143 after
  SIGTERM and 129 after SIGHUP. When a terminal closes, the shell sends SIGHUP
  to every process of the job. `docker compose up` then ends at once and
  leaves the containers running, so `wphx dev` runs `docker compose down`
  itself. Its output can no longer be written by then; a write that fails
  because the terminal or the reader of a pipe has gone also makes it stop
  this way. Outside Windows it leaves its watch subscriptions to the end of
  the process instead of closing them one by one: on macOS each close waits
  until fseventsd has restarted the FSEvents stream, which took up to 2.9 s
  for each of the 17 subscriptions of a new plugin on a loaded Mac.
- **Ctrl-C during a build.** A terminal's Ctrl-C also reaches the step of the
  build that runs: a Haxe compile (typing, editor, markup or private PHP), the
  start of a compile server, the TypeScript check, WordPress's bundler or `php -l`.
  The build stops at once with `WPHX2105`, which names that step,
  publishes nothing, and the shutdown follows. A build runs synchronously,
  so a signal that ends no step, because it comes between two of them or goes
  to the `wphx dev` process alone (`kill -INT <pid>`), takes effect when the
  build is ready to publish. The build then stops with `WPHX2105` too, and
  publishes nothing. Each step has a time limit (120 s for the typing
  compile).
- **Ctrl-C during the shutdown** (or SIGTERM, for example a second Ctrl-C)
  stops every process that `wphx dev` started at once with SIGKILL: the
  process group of each compile server, each service's process tree, and a
  background PHP quality gate or typing check. It prints `WPHX2106` with what
  may still run, and exits. The shutdown can wait up to 3 s for a service
  that ignores SIGTERM, and up to 10 s for `docker compose down`. Only a
  WordPress site's containers can remain; the message gives the command that
  stops them. The next `wphx dev` in the project replaces the containers of a
  kept site. The containers and volumes of a `Dev.wordpress()` site remain
  until `docker compose --project-name <site> down --volumes`.
- **The compile servers**: one for the typing compile, and one for each other
  kind of compile (the settings check, the private PHP and each editor
  script), started when a build first needs it. Each runs in a process group
  of its own outside Windows, and every stop signals that whole group. `haxe`
  on PATH is often the Lix shim: a Node program that listens on the server's
  port and starts the real Haxe server as its own child, so stopping only the
  shim could leave that child running. A terminal's Ctrl-C does not reach
  these servers; `wphx dev` stops them.
- **`kill -9` or a crash.** Nothing runs the shutdown. Each external service
  stops anyway, because its service host stops the service's process tree
  when its connection to `wphx dev` closes. The compile servers keep running
  until the next `wphx dev` in the project. That one finds them through the
  lease, which names each with its port, and stops each one's process group
  with SIGKILL, but only while the group's leader is still that server: the
  process the lease names, running with `--wait <that port>`. Once a server has ended, its process ID can
  name a group of another program; when such a group still holds a process
  that runs with `--wait`, `wphx dev` warns (`WPHX2100`) and gives the command
  to stop it instead. A background PHP quality gate that was running finishes
  or fails on its own. A kept WordPress site keeps running until the next
  `wphx dev` with services in the project, which replaces its containers. A
  `Dev.wordpress()` site keeps running until it is removed by hand, because
  its Compose project is named after the process ID of the `wphx dev` that
  started it.
- **Temporary directories.** wphx makes its private directories in the
  system temporary directory, named `wordpresshx-<kind>-<process ID>-XXXXXX`:
  two for as long as `wphx dev` runs (`compile-server` for the compile
  server's compiles and `watch-probe` for its watch check), and one for each
  build step that needs one, such as the PHP quality gate. Each start of
  `wphx dev` removes those that a wphx which ended without its cleanup left: a
  real directory (no link is followed, also not inside it) that belongs to
  this user, is closed to others (mode `0700`) and names a process that has
  ended. A directory named without a process ID, as earlier versions of wphx
  named them, is removed once it is older than a day. Whether a process runs
  is checked among the processes that this `wphx dev` can see, so a wphx in a
  container that shares this temporary directory could lose its directories.

`packages/cli/scripts/test-dev-shutdown.py` checks this with the real Lix shim
and Haxe 4.3.7. After `kill -9`, the next start stops the killed session's
shim and real Haxe server and removes its directories. It removes stale
directories while it keeps a live one, a new one without a process ID, one
that others may read, a link and, where `sudo -n` works, one of another user.
Ctrl-C during a build whose macro sleeps for 60 s exits 130 within 15 s with
`WPHX2105`. A stale lease that names another program's `--wait` process group
leaves that group running, with `WPHX2100`. Closing a pseudo-terminal with
SIGHUP to the process group exits 129. Ctrl-C while each close of a watch
subscription blocks for 2 s (a stand-in for macOS under load) exits 130
within 15 s. Each time, no process of the server, no lease and no directory
of the session remains.
`scripts/dev-loop/test-production.py` checks that a second Ctrl-C, while the
shutdown waits for a service that ignores SIGTERM, exits within 2 s with
`WPHX2106` and leaves no process of the service or the server, and that SIGHUP
to the process group stops both services and the server, with exit 129.
`scripts/scaffold/test-plugin-production.py` sends SIGHUP to the process group
of a session with a real WordPress 7.0 site: exit 129, the containers and
network are gone, the volumes are kept and the lock is removed. Not tested:
Windows, Ctrl-C during a step of a build other than the typing compile, a
forced exit with a real WordPress site, and `kill -9` with a
`Dev.wordpress()` site.

### Project layout

A plugin keeps its code in three packages, one for each lane. For the entry
point `typed.news.Site` they are:

| Directory | Code | Compiled by |
| --- | --- | --- |
| `src/typed/news/` | `Site.hx`, hook callbacks, route handlers, loaders, settings and attributes classes | stock Haxe, into the private PHP runtime |
| `src/typed/news/markup/` | server HXX: render functions, settings page intros, markup hook callbacks | reflaxe.php, into public PHP |
| `src/typed/news/editor/` | block views, sidebars, stores | Genes, into JavaScript |

`wphx new plugin` writes one `import.hx` in each of the two lane packages,
which the author then owns:

```haxe
// src/typed/news/markup/import.hx
// Imports for every module of the markup package: server HXX that reflaxe.php compiles to PHP.
// A type imported here wins over a class of the same name in your plugin.
import wordpress.hx.hxx.*;
import wordpresshx.I18n.*;
import wordpresshx.api.*;
```

```haxe
// src/typed/news/editor/import.hx
// Imports for every module of the editor package: browser code that Genes compiles to JavaScript.
// A type imported here wins over a class of the same name in your plugin.
import wordpress.hx.gutenberg.block.*;
import wordpress.hx.gutenberg.browser.*;
import wordpress.hx.gutenberg.components.*;
import wordpress.hx.gutenberg.editor.MetaControl;
import wordpress.hx.gutenberg.react.DomTypes;
import wordpress.hx.gutenberg.react.Hooks;
import wordpress.hx.gutenberg.react.ReactTypes;
import wordpresshx.I18n.*;
```

`MetaControl` is what a meta panel's control of the plugin's own takes
([Editor entries](#editor-entries-sidebars-stores-and-code-that-runs-when-the-editor-loads)).
The React lines import modules, not a package: `ReactNode` and `useState`
are declared inside `ReactTypes` and `Hooks`, and a package wildcard such as
`import wordpress.hx.gutenberg.react.*;` finds only a type named like its
module, so it would not find them. Delete a line that the lane does not use:
Recipe Cards' editor package uses `useState` and no other part of React, so its
`editor/import.hx` has only the `Hooks` line of them.

Haxe adds the imports of an `import.hx` to every module in its directory and
below. So the modules of a lane start without import lines, and an import that
several of them need goes into the lane's `import.hx` once. They need no
import for the plugin's own classes either: Haxe looks for a type in the
module's package and then in each parent package, so `markup/RecipeCard.hx`
uses `Card` and `CardSettings` from `recipe.cards` as they are. Haxe finds a
parent package's module only by its own name, not the other types that the
module declares; Todo Data-Store Lab's `editor/import.hx` therefore imports
`todo.lab.TodoDomain` for its `SyncResult` and `TodoState`. `Site.hx` imports
each lane with one wildcard: `import recipe.cards.editor.*;` and
`import recipe.cards.markup.*;`.

Keep one `import.hx` for each lane, and none in the entry package: there it
would apply to both lanes, which compile for different platforms. The lanes
do not read each other's file. Each compile sees the other lane's package
only as stand-in classes (see
[Two compiles, one declaration](#two-compiles-one-declaration)), and a
stand-in is built without reading that package's `import.hx`. The typing
compile, `wphx test` and the reflaxe.php compile read the markup package's
`import.hx`; the editor compile reads only the editor package's. A markup
directory without a Haxe module, such as the one `wphx new plugin` writes
with only its `import.hx`, is not a markup package yet, so the build runs no
markup compile until it has a module; other files there, such as a README,
do not count.

Good to know:

- An import of a module (`import wordpress.hx.gutenberg.react.ReactTypes;`)
  or of a class's static fields (`import wordpresshx.I18n.*;`) loads that
  module in each compile of the lane. A package wildcard
  (`import wordpresshx.api.*;`) loads a module only when code names one of
  its types. The three examples build byte-identical PHP and JavaScript with
  their `import.hx` files and without them.
- A type from a package wildcard wins over a type with the same name in the
  module's own package or a parent package (Haxe 4.3.7). A plugin class
  `recipe.cards.Post` would be `wordpresshx.api.Post` in the markup package:
  give it another name, or import it by its full path in the module.
- An error in an `import.hx` is reported there, with its line and column:
  an import of a missing type on line 5 of the markup package's file fails as
  `src/recipe/cards/markup/import.hx:5:8: wphx WPHX2002 [haxe-typing-and-plan]: Type not found : does.not.Exist`.
- Haxe's display server (`haxe --display`) resolves the names that come from
  an `import.hx` or a parent package, for a hover type, go to definition and
  completion; see [Editor setup](#editor-setup).
- `wphx dev` rebuilds when an `import.hx` changes, also when the typing
  compile runs in the managed compile server.

What checks it: `scripts/scaffold/test-plugin-production.py` checks that a
new plugin has the two author-owned `import.hx` files and builds with no
markup package, also with a `.DS_Store` and a README in `markup/`;
`scripts/scaffold/test-plugin-markup.py` checks that a markup module whose
imports are in `import.hx` builds the same plugin folder and ZIP, byte for
byte; `scripts/scaffold/test-plugin-dynamic-block.py` checks that neither
lane reads the other's `import.hx` (an import of a missing type that only
the other lane would read passes `wphx check`, and fails in its own lane);
and the three examples use one `import.hx` for each lane. The load order,
the wildcard precedence, the display server and the `wphx dev` rebuild were
checked by hand on 2026-12-09, with scratch projects; no test covers them.

### Instructions for coding agents: `AGENTS.md`

`wphx new` and `wphx init` write an `AGENTS.md` into the project,
which many coding agents read when they start. It is for an agent, or a
person, who knows PHP and TypeScript but little Haxe, and it replaces this
README for ordinary work. An agent reads the file in every session, so a
plugin's `AGENTS.md` is a short core of at most 750 words: the loop, which
package holds which code, the rules, and a list of the guide's pages. The
pages are in `.wphx/runtime/ide/guide/plugin/`, one for each kind of code, and
an agent reads one when it needs it. Counted on 2026-12-26 with the public
tokenizer o200k_base, the core is about 1,200 model tokens and a page 400 to
1,500; before the split the file was 5,960. A theme's `AGENTS.md` is one file
of at most 3,000 words.

Together, the texts hold:

- the loop of `wphx check --json`, `wphx test`, `wphx build` and `wphx dev`,
  with an example of an error as JSON;
- which package holds which code;
- the public API as one small project, a file for each declaration;
- the parts of Haxe that differ most from PHP and TypeScript;
- what the compiler does not check, and the escape hatches to name in a review;
- what WordPressHx cannot do yet, so that the agent stops instead of
  inventing an API.

A theme's file has the theme API only.

You own `AGENTS.md`. Add your project's rules to it; no `wphx` command changes
it, so a later wphx does not update it either. The pages belong to wphx:
`wphx new`, `wphx build` and `wphx dev` write them for the installed version,
and a change to them is lost. Git ignores them, so in a fresh clone the first
build writes them. Neither is in the ZIP. The texts are in
[`assets/agent-guide-plugin/`](assets/agent-guide-plugin),
[`assets/scaffold-agents-plugin.md`](assets/scaffold-agents-plugin.md) and
[`assets/scaffold-agents-theme.md`](assets/scaffold-agents-theme.md), which wphx
embeds, and `wphx new` fills in the project's name, slug and package, the
version of wphx and the WordPress profile. Change them when the public API
changes.

Claude Code does not read `AGENTS.md` in two cases: when it is older than
2.1.277, and when the project or a folder above it has a `CLAUDE.md`, a
`.claude/CLAUDE.md` or a `CLAUDE.local.md`. In both cases, a `CLAUDE.md` in the
project with the line `@AGENTS.md` makes it read the file. (Source:
[Claude Code's documentation](https://code.claude.com/docs/en/memory), read on
2026-12-23.)

What checks it: `packages/cli/scripts/test-agent-instructions.py` makes a
plugin and a theme with wphx and reads the file and the pages from the project.
Every code block must be a whole file that names its path. The script writes these files
into the project, which `wphx build` must accept without a warning and whose
tests must pass, a plugin's on the interpreter, PHP and Node. A build does not
compile an editor module that nothing in `Site.hx` leads to, so `Site.hx` must
name each editor example. The script also compares the JSON example with what
`wphx check --json` prints for that mistake, and checks that wphx knows each
command, the word limits, that the core names each page, and that a build
leaves an edited `AGENTS.md` alone and writes a missing or changed page again.
It does not check the sentences, the short code inside them, or that an agent
works better with the file.

### Editor setup

`wphx new` sets up a new project for the VS Code Haxe extension
(`nadako.vshaxe`): install the extension, open the project's folder, and
hover, completion, signature help, go to definition and diagnostics work in
its Haxe files, `Site.hx` included. Nothing else needs to be set, with two
exceptions. When `wphx setup` has not run on this computer, the first
`wphx build` or `wphx dev` writes the configuration, and until then the
extension does not find it. And when you add the first Haxe module to the editor or markup
package, run `wphx build` once, or keep `wphx dev` running, which writes the
configuration again on its next build. Until then that package is typed
with the configuration of a plugin that does not have it, and `Site.hx` and
the new module can show false errors.

wphx writes two things:

- `.vscode/settings.json`, which `wphx new` writes once (and `wphx init`
  only when the project has none); you own it. It gives the extension one
  Haxe configuration for each compile of a plugin, and the extension uses
  the first whose `files` pattern matches the file in the editor:
  `wphx editor` in the editor package (`src/<package>/editor/`),
  `wphx markup` in the markup package, and `wphx server` for every other
  Haxe file. It also sets `haxe.diagnosticsForAllOpenFiles` to `false`, so
  that the extension does not type an open file of one compile with another
  compile's configuration, and `haxe.buildCompletionCache` to `false`: that
  build is a compile that is not a display request, and in the editor
  compile it would need the files that only a build writes. A theme gets the
  markup and server configurations, and a site the server configuration only.
- `.wphx/runtime/ide/`: `server.hxml`, `editor.hxml` and `markup.hxml`, the
  WordPressHx API below `api/`, and below `guide/` the
  [pages for coding agents](#instructions-for-coding-agents-agentsmd). Each hxml holds the arguments of one of
  wphx's compiles of the project, made by the same functions as the
  compile's own arguments, less what only a build needs: the editor file is
  the block script's compile without the files it writes, and the markup
  file has no plugin plan, types the package with `include`, and names the
  default PHP namespace. Haxe runs it in the project root; it names the SDK and its Haxe
  libraries by absolute path, so it belongs to this machine, and the
  `.gitignore` that `wphx new` writes already leaves `.wphx/runtime/` out
  of Git. `wphx new` writes the files, after `wphx setup`, and `wphx build` and `wphx dev` write
  them again at the start of each typing compile, a file only when its
  bytes change; `wphx check` writes nothing. While the editor or markup
  package has no Haxe module, its file includes `server.hxml`, with a
  comment that says why. All three files define
  `wordpress-hx-ide`, so that `WordPress.plugin` reports an error in one of
  its declarations as a diagnostic: without it, Haxe 4.3.7 answers the
  extension's diagnostics request with nothing when the error comes from
  inside a macro that `WordPress.plugin` types. The same define shows
  [values that can be null](#values-that-can-be-null), which Haxe 4.3.7 finds
  for that request but leaves out of its answer.

Another editor that runs the Haxe language server (the server of the VS
Code extension, which other editors also use) can load the same files: give
it `.wphx/runtime/ide/server.hxml` with the project root as its working
directory, and the editor and markup files for those packages, and turn its
completion cache build off. A Haxe display request of another kind, such as
`haxe .wphx/runtime/ide/server.hxml --display <file>@<offset>`, answers too.

What works, checked with the requests that the extension sends:

- in `Site.hx` and other server code, through `server.hxml`: hover on hooks,
  callbacks, route handlers and `Priority` constants, completion after
  `Hook.`, `Hooks.` and `CoreHooks.` and of the option names of
  `WordPress.plugin`, signature help inside `Hook.filter(`, go to definition
  and usages, and diagnostics: none on a correct plugin, and a mistake such
  as a filter callback without the filtered value shown as its `WPHX7117`
  error at the callback, also through one Haxe compile server as the
  extension keeps. Completion after `CoreHooks.`, with its 1,494 fields,
  answered in 1 to 2 s warm through a compile server on a 12-core Mac at a
  load average of 34 to 44, and the documentation of the item that the
  editor shows, which the extension asks for with a request of its own, in
  about 4 KB;
- in the editor package, through `editor.hxml`: hover and completion
  outside HXX markup, such as on a block view's `props` or a sidebar view's
  state, and no false diagnostics, also in a plugin with a sidebar and no
  block;
- in server code and in the editor package: a value that can be null where
  the type takes none, or in a text, at the place that `wphx check` reports,
  with its fix. When a function has another error, it shows no null until that error is
  gone: Haxe leaves the code with the error out, such as a test for null, and would then find a null
  in correct code. The extension asks for these when a file is opened
  or saved, not while you type. The editor can miss a null that `wphx check` reports, such as in a function that calls a
  macro of your own as a statement;
- in the markup package, through `markup.hxml`: hover outside HXX markup,
  and a mistake inside it, such as a field that the attributes class does
  not have, shown as Haxe's error at the field.

Limits today:

- Switching between files of two compiles switches the configuration, and
  the extension restarts its Haxe server for each switch: the first request
  after it waits until Haxe has typed that compile again.
- Requests in the editor configuration are slow: each one types the
  plugin's blocks and views again (`WordPress.retypeProjectSources`, as in
  wphx's own compile on a compile server).
- An error in a block view that a block names (such as `RecipeEditor.edit`)
  shows no diagnostic in the editor; `wphx dev`, `wphx check` and a direct
  `haxe .wphx/runtime/ide/editor.hxml --display ...` report it
  (`wordpresshx-3jg`).
- Inside HXX markup (`<div ...>`), hover and completion answer nothing.
- Haxe Formatter, which the extension uses for "Format Document", breaks some
  markup in its version 1.18.0, and wphx then reports `WPHX2002` with
  `Unterminated markup literal`. This happens when a whole value, such as what a
  function returns, is one element that ends in `/>`, and a line break follows
  its name or it holds a `>`, as in an arrow function; and when the value is a
  fragment `<>...</>`. Write a closing tag, as in
  `<TextControl ...></TextControl>`, or put the markup in an element such as
  `<div>` (`wordpresshx-khj.1.198`).
- In the server configuration, `Site.hx`'s `import <package>.editor.*;`
  is marked unused (faded, with a fix that removes it). Keep it: the editor
  compile names the block views through it (`wordpresshx-uie`).
- The markup configuration has no plugin plan, so it does not check a
  markup function's parameters against the plan, as `wphx check` does.

What checks it: `packages/cli/scripts/test-display-requests.py`, given the
wphx entry, makes a plugin with `wphx new plugin`, checks its
`.vscode/settings.json` against a hand-written one, and sends every request
of the next section through `.wphx/runtime/ide/server.hxml` alone, then
through one compile server; `scripts/examples/test-first-vertical-build.py`
asks Recipe Cards through each of the three files after `wphx build`, and
`scripts/examples/test-editor-examples.py` asks the sidebar example through
`editor.hxml`; `scripts/scaffold/test-production.py` checks that
`wphx init` keeps a project's own `.vscode/settings.json`, and still
publishes a project that wphx cannot load yet, without the configuration.

The VS Code extension's own language server (vshaxe 2.34.1) was driven over
its protocol by hand on 2026-12-10, on Recipe Cards, through the three
configurations in turn. In `Site.hx` it showed the hover, completion after
`Hooks.`, signature help, and the `WPHX7117` diagnostic at the callback,
and cleared it after the fix; in the markup package, the hover and Haxe's
error at the field; in a block view, the hover, and nothing for a mistake
(`wordpresshx-3jg`). On a 12-core Mac at a load average of 30 to 40, a
warm request in the server configuration took about 0.1 s and diagnostics
0.2 to 0.6 s; the first request after a switch took about 19 s for the
editor configuration and about 2 s for the markup one, and a later request
in the editor configuration about 10 s.

### Editor requests inside `WordPress.plugin`

An editor asks Haxe about the code at the cursor with display requests
(`haxe --display`): hover, completion, signature help, go to definition,
and the usages of a name. Inside `WordPress.plugin` they answer in the
`hooks`, `routes` and `settings` entries and in the option names:

- Hover on the hook or the callback of any `hooks` entry shows its type,
  as on a route handler or a sanitize method.
- Completion after `Hooks.` lists the hook fields, also in an entry that
  has no callback yet, and completion after `CoreHooks.` the core hook
  fields. Completion in the options object lists the options that it does
  not set yet.
- Signature help inside `Hook.filter(` shows the parameters and the
  documentation of `Hook.filter`.
- Go to definition and the usages of a callback or of a `Priority`
  constant, such as `Priority.Late`, find them in the entries.

An editor gets these answers through the configuration that wphx writes
([Editor setup](#editor-setup)), which has the project API on the class
path and the `wordpress-hx-*` defines that wphx passes.

A display request is a compile that does not inline. Except for usages and
implementations, it also does not type the bodies and field initializers of
other modules: Haxe answers once it has typed the code at the cursor. The
checks of `WordPress.plugin` need both: a hook's name is the initializer of
its field, and a priority must be a constant. So in a display request of the
server compile, `WordPress.plugin` and each declaration in its lists only
type what is written; they check, collect and write nothing. The editor's
diagnostics request is a full compile: it runs every check and reports a
mistake with its `WPHX7nnn` code, as `wphx check` does.

The server compile types only what it owns: all of a hook, a route or a
settings page, and a block's attributes class and its `render` and `load`
functions. The editor compiles, which Genes runs for the `blocks` and
`editor` lists, type those entries through the Gutenberg builder as in a
build. So a block's edit view, a name that only a block's own type
resolves, such as `category: Widgets`, and an editor entry have their types
in an editor compile; in the server compile a request there answers with
nothing.

Haxe refuses a macro call that lacks a required argument before the macro
runs, with "Not enough arguments". The editor then gets no answer about
that entry, and none about a later entry while that one is incomplete. So
every argument of the declarations in the lists of `WordPress.plugin` is
optional in the signature only: `Hook.action`, `Hook.filter`, `Rest.get`,
`SettingsPage.of`, `Blocks.dynamicBlock`, `Blocks.staticBlock`,
`Blocks.deprecated`, `Editor.sidebar`, `Editor.store` and `Editor.onLoad`.
Completion in `Blocks.staticBlock(No)` lists the imported `Note` before
the options are written, as it does in a static block's `deprecations:
[Blocks.deprecated(No)]`, and a hover on an entry answers while an entry
before it is still `Hook.filter()` or `Blocks.dynamicBlock(Banner)`.

The editor compiles type an entry that is still being typed only as it is
written, as the server compile types every entry: a block or a sidebar
without options yet, and a declaration without arguments. Their checks
would refuse such an entry before they reach the cursor. A
`Blocks.deprecated` entry without options yet has its attributes class
typed as written and is left out of what the Gutenberg builder gets, which
types the rest of its block as in a build. The editor compiles still check
the other entries, so a request inside an options object that is partly
written can answer with an error such as [`WPHX7060`](#wphx7060). VS Code
sends the entry point to the server configuration, which does not run
these checks in a display request.

A build names each missing required argument and suggests a fix:

- a declaration called without arguments, such as `Hook.filter()`, is
  [`WPHX7062`](#wphx7062);
- a block, a sidebar or a `Blocks.deprecated` entry without its options is
  [`WPHX7063`](#wphx7063);
- a hook registration without a callback is [`WPHX7121`](#wphx7121);
- a route without a permission or a handler is [`WPHX7202`](#wphx7202) or
  [`WPHX7203`](#wphx7203).

Options written as `null` are not left out: the options of a block, a
sidebar or a `Blocks.deprecated` entry written as `null` are not an object
literal ([`WPHX7012`](#wphx7012)).

A hook priority of another type than `Int` or `Priority`, such as
`"late"`, is [`WPHX7103`](#wphx7103) at the priority, as a priority that
is not a constant is.

What checks it: `packages/cli/scripts/test-display-requests.py` sends these
requests in the JSON-RPC form that the VS Code Haxe extension uses, each to
its own Haxe process, to a plugin with five `hooks` entries, a route, a
settings page and an activation callback, and to the blocks and the
sidebar of `test/editor-entry` in the server compile and the editor
compiles. It compares each answer with a hand-written one, checks that no
display request writes the plugin plan, and checks that the diagnostics
request reports a filter callback without the filtered value and an entry
without arguments. `packages/cli/scripts/test-project-api.py` compiles each
missing argument and a `String` priority, and compares the error with a
hand-written one.

### Diagnostics and source positions

When a Haxe compile fails (the project's typing, the editor compile through
Genes, the markup compile through reflaxe.php, the private PHP compile, or
`wphx test`), wphx reads what Haxe printed on stderr and points the diagnostic
at the error's file, line and column. In a terminal each error is one line that
starts with `path:line:column:`, so terminals and editors can link it; the
first line also carries the code and the stage. Haxe's notes follow as `... `
lines, and a note at another place keeps its own position:

```text
src/pos/check/Site.hx:10:27: wphx WPHX2002 [haxe-typing-and-plan]: Field get overrides parent class with different or incomplete type
  ... $HAXE_STD/haxe/ds/StringMap.hx:46:11: Base field is defined here
  ... error: Null<String> should be Null<Int>
  fix: Fix the reported Haxe source error and rerun the command.
```

(`$HAXE_STD` stands for the absolute path of Haxe's `std` directory, which the
terminal prints in full.)

With `--json`, the diagnostic's `source` holds the position, and `notes` holds
each note with its own `source`:

```json
{"source": {"path": "src/pos/check/Site.hx", "origin": "project", "line": 10, "column": 27, "endLine": 10, "endColumn": 30},
 "notes": [{"message": "Base field is defined here",
            "source": {"path": "<haxe-std>/haxe/ds/StringMap.hx", "origin": "external", "line": 46, "column": 11, "endLine": 46, "endColumn": 14}},
           {"message": "error: Null<String> should be Null<Int>", "source": {"path": "src/pos/check/Site.hx", "origin": "project", "line": 10, "column": 27, "endLine": 10, "endColumn": 30}}]}
```

- Lines and columns count from 1. A column counts Unicode code points, as Haxe
  does, and a tab is one column. Editors that speak the Language Server
  Protocol count UTF-16 units, so a character outside the Basic Multilingual
  Plane (such as an emoji) earlier on the line moves their column by one; wphx
  does not convert. `endColumn` is the column after the range, as Haxe's
  `characters 23-25` gives it. For Haxe's `lines 13-15` form, `source` has
  `line` and `endLine` and no columns.
- `origin` says where the file is. `project`: a project file, with a path
  relative to the project root. `generated`: a file that wphx wrote, below the
  state root (`paths.stateRoot`, relative) or in a temporary build stage.
  `external`: a file outside the project, such as a Haxe library.
- No string in a JSON event holds an absolute path of your machine
  ([ADR-016](../../docs/adr/016-project-and-cli-configuration.md)). This
  covers `source` and `notes[].source`, and also the text fields: `message`,
  `problem`, `remediations`, `notes[].message`, each `errors[]` entry's
  `message`, `problem` and `fix`, the `reason` of `command-completed`, and the
  strings of every other event. The same applies to `wphx doctor --json` and
  to the JSON error that a command prints before it finds a project. A file
  of the project has its project-relative path (the project root itself is
  `.`). A file outside the project is named below a root: `<wphx-api>/` (the
  compile-time API that wphx stages for a compile), `<editor-build>/` and
  `<markup-build>/` (the editor and markup compiles' stages), `<browser-sdk>/`
  (the SDK, in a checkout or in the npm package), `<haxe-std>/` (Haxe's standard library),
  `<haxelib:NAME>/` (the Haxe library NAME, from the directory that holds its
  `haxelib.json`), or `<external>/` with the file name alone for any other
  file. A text names a file the same way that `source` does, so Haxe's
  `.../haxe/versions/4.3.7/std/haxe/ds/StringMap.hx:46:` becomes
  `<haxe-std>/haxe/ds/StringMap.hx:46:` in `message`. A `~/` path and a
  `file://` URL of a path are named the same way. In a text, an absolute path
  is a file of your machine when it is below the project, a named root, your
  home folder or the temporary folder, when it has two segments or more and
  exists, or when it has three segments or more and its parent folder exists.
  Every other absolute path, such as a REST route (`/wp-json/acme/v1`,
  `/users/me`), stays as it is, and so does a URL. The terminal shows absolute
  paths instead, where an editor opens them.
- After successful typing, `wphx build`, `wphx check` and `wphx dev` show
  each project warning with its `WPHX` code, source position and suggested fix.
  In JSON, each gets a separate diagnostic with `severity` set to `warning`
  and the current build ID. These warnings leave the exit status unchanged.
  Ordinary compiler and library warnings stay out of this list.
- The diagnostic points at the first error in a project file, or else at the
  first error with a position. Warnings, and the `... ` lines that continue a
  warning, are not errors. Lines that Haxe prints on stdout, such as `trace`
  output, are not read.
- A failure that names a file but no place in it, such as a missing
  `.wphx/bootstrap/project.hxml`, has `source` with `path` and `origin` only.
  A failure with no file, such as a Haxe error without a position
  (`Type not found : a.Nope`), has no `source`: wphx never points at an
  invented line.
- The JSON `message` is Haxe's report, every error and note, with each path
  named as above; `source`, `notes` and `errors` are its structured form.
  Codes that the Gutenberg profile puts in its messages, such as `WPX3207`,
  stay in the message.
- Compatibility: this changed `wordpress-hx.cli-event.v1` incompatibly while
  wphx is still 0.0.0 and unpublished. Before, every diagnostic had a
  `source`, with `line` 1 and `column` 0. Now `source` is optional, `column`
  and `endColumn` are 1 or more, `origin` is required, and `notes` is new.
  Later, also before the first release, `policySha256` and `reportSha256` of
  the PHP checks became `policyDigest` and `reportDigest`, as the other digests
  are named, and the schema lost the commands, fields and values that wphx
  never sends, such as the service kind `nextjs`.

`packages/cli/scripts/test-diagnostic-positions.py` checks this: Haxe output
written by hand, read by the parser on the Haxe interpreter, messages written
by hand whose absolute paths the interpreter rewrites, and twelve real
compiles (a type error, a `WordPress.plugin` macro error, a `WordPress.plugin`
check with its own code, two checks with codes, a parse error, a macro's
two-line warning before its error, an override whose note is in the standard
library, a macro exception that quotes absolute paths, code that only the
private PHP compile sees, an error in the editor package, an override in the
editor package whose note is in a Haxe library, and code that reflaxe.php
refuses), each with a hand-written position in `source`, in the notes and on
the terminal lines. One more compile has the crash without a position that is
described below. In each run, no string of any JSON event may hold an
absolute path, the home folder or the test's temporary folder, and the same
holds for `wphx doctor --json`, the JSON error of a command outside a project,
and every `wphx test --json` run of `test-wphx-test.py`
(`validate_no_machine_paths` in `scripts/project-cli/test-contract.py`, which
also checks the contract's event fixtures and refuses eight events that leak
a path).
`packages/cli/scripts/test-wphx-test.py` checks the `source` of `wphx test`
failures, including a static initializer that prints a `trace` before it
throws.

One error of Haxe 4.3.7 has no position: `Invalid_argument("List.map2")`. Haxe
crashes at a `throw` that is a value in an object with another value after it,
such as `{minutes: throw "later", servings: 2}`. The fix that wphx prints names
the function; write the `throw` before the object. A `throw` that only runs
sometimes, as in `minutes: found ?? throw "none"`, compiles.

### Codes of the compile-time checks

`WordPress.plugin`, `tr`, `trn` and the other compile-time parts of the
project API report each mistake as a Haxe error at the place in your source
to change. Each of these errors has a stable code from `WPHX7000` to
`WPHX8999`, a problem that names what you wrote, and one fix with your own
names in it:

```text
src/recipe/cards/Site.hx:6:64: wphx WPHX7009 [haxe-typing-and-plan]: `updateUri` is `http://updates.example.com/recipe-cards/`, which does not start with `https://`.
  fix: Set `updateUri` to `https://updates.example.com/recipe-cards/`.
```

Haxe prints the error itself as `WPHX7009: <problem>. Fix: <fix>.`, so an
editor that runs Haxe shows the same text. wphx reads the code and the fix
back from Haxe's report, whichever compile reported the error:

- In a terminal, each error with a code prints its own `fix:` line under it.
  The first error's code is in the heading; a later error shows its code
  before its problem.
- With `--json`, the diagnostic's `code` is the code of the error it points
  at, instead of the code of the failing compile (`WPHX2002` for a typing
  error, `WPHX5200` for the private PHP compile). `problem` is that error's
  problem without the code and the fix, `remediations` holds its fix alone,
  and `reference` is the link to its row in the table below, on the `main`
  branch (the table only grows, so an older code keeps its row). `errors`
  lists every error of the compile with its `message` and `source`, and, for
  an error with a code, its `code`, `problem`, `fix` and `reference`.
- A report is one line: author code that a problem or fix quotes has its
  line breaks written as `\n` and is cut after 60 characters with `...`.
- The exit code, the stage and the JSON `message` (Haxe's report) do not
  change.

A code names one mistake, wherever it is made: `WPHX7006` is any option set
twice, in `WordPress.plugin` or in another declaration, and its fix names the
option. The table shows each fix as a template, where a name in braces, such
as `{option}`, stands for what the error fills in. A code keeps its meaning and is never
given to another mistake; a code that the project API no longer reports is
listed as retired. For an unknown option (`WPHX7007`) the fix names the
option it is likely a misspelling of (at most two letters added, removed or
changed), else the options themselves, or for `WordPress.plugin`, whose list
is long, this paragraph. `WordPress.plugin` takes `name`, `description`, `version`,
`author`, `license`, `updateUri`, `namespace`, `restNamespace`, `settings`,
`postTypes`, `taxonomies`, `notices`, `adminPages`, `hooks`, `routes`, `blocks`, `editor`,
`onActivate`, `onDeactivate`, `onUninstall`, `keepDataOnUninstall` and `externPhp`; `tr` and `trn` take `context` and
`comment`. The hundreds group the codes:

| Codes | Mistakes |
| --- | --- |
| `WPHX70nn` | `WordPress.plugin` and its options, and what every declaration shares: options, string literals, callbacks, the plugin plan |
| `WPHX71nn` | hooks |
| `WPHX72nn` | REST routes |
| `WPHX7300`-`WPHX7349` | settings pages |
| `WPHX7350`-`WPHX7379` | admin notices |
| `WPHX7380`-`WPHX7399` | admin pages and their forms |
| `WPHX74nn` | blocks, and the root element of a dynamic block's markup |
| `WPHX75nn` | loaders |
| `WPHX76nn` | editor entries and browser code |
| `WPHX77nn` | the markup package |
| `WPHX7800`-`WPHX7849` | activation, deactivation and uninstall |
| `WPHX7850`-`WPHX7899` | translations: `tr` and `trn` |
| `WPHX7900`-`WPHX7919` | the program that `wphx test` runs |
| `WPHX7920`-`WPHX7999` | posts, post types, post meta and taxonomies |
| `WPHX80nn` | themes |

The plugin plan in `WPHX7005` is what `WordPress.plugin` records while Haxe
types the project; wphx generates the plugin's PHP from it and compiles the
entry point again to check that the declaration still says the same. They
differ only when something changes the declaration between the two builds,
such as a project macro or `#if php`, or when WordPressHx has a defect.

`project-api/wordpresshx/_internal/PluginErrors.hx` gives each code its
summary and fix, and `scripts/plugin-error-codes.py --write` writes the table
below from it. `scripts/test-project-api.py` fails when the table differs
from `PluginErrors`, when nothing reports a code, when a summary, fix or
expected message uses a word for WordPressHx internals, or when code in
`project-api` reports an error through Haxe's `Context` itself instead of
through an entry of `PluginErrors`.

Some fixes name two actions, because either one is right depending on what
the code is for. Examples: [`WPHX7209`](#wphx7209): remove the route if it repeats the
one above it, or give it another path if it should answer other requests.
[`WPHX7218`](#wphx7218): add the value to the path if the handler reads it from
the URL, or remove the parameter if it does not need it.
[`WPHX7701`](#wphx7701): name a markup function only in a `WordPress.plugin`
registration, or, if other code needs what the markup package holds, move that
code out of the markup package.

In the Fix column, a name in braces, such as `{option}`, stands for one of your
own names; the error message fills it in.

<!-- BEGIN plugin-error-codes: written by packages/cli/scripts/plugin-error-codes.py --write -->
| Code | Meaning | Fix |
| --- | --- | --- |
| <a id="wphx7001"></a>`WPHX7001` | A project declares `WordPress.plugin` twice. | Remove this `WordPress.plugin` call. |
| <a id="wphx7002"></a>`WPHX7002` | The project's `profile.id` is not a WordPress version that `WordPress.plugin` builds for. | Set `profile.id` in `wordpress-hx.json` to `wp70-release`. |
| <a id="wphx7003"></a>`WPHX7003` | The `projectId` in `wordpress-hx.json` cannot be a WordPress plugin slug. | Set `projectId` in `wordpress-hx.json` to `{slug}`. |
| <a id="wphx7004"></a>`WPHX7004` | `WordPress.plugin` is declared outside the project's entry point class. | Move this `WordPress.plugin` call into `{entryPoint}`. |
| <a id="wphx7005"></a>`WPHX7005` | The plugin plan differs from the `WordPress.plugin` declaration, or the functions it names, that the plan was written from. | Remove any project macro or `#if` that changes `WordPress.plugin` or the functions it names between builds; if there is none, report it at https://github.com/fullofcaffeine/wordpresshx/issues. |
| <a id="wphx7006"></a>`WPHX7006` | A declaration sets one option twice. | Remove one of the two `{option}` fields. |
| <a id="wphx7007"></a>`WPHX7007` | A declaration has an option that does not exist. | Rename `{option}` to {choice}, or remove it. |
| <a id="wphx7008"></a>`WPHX7008` | A value that wphx reads while it builds is not a string literal. | Write it as a string literal in quotes, such as `{example}`. |
| <a id="wphx7009"></a>`WPHX7009` | `WordPress.plugin` `updateUri` is not an https address with a host. | Set `updateUri` to `{uri}`. |
| <a id="wphx7010"></a>`WPHX7010` | The plugin's default REST namespace is one in which WordPress registers its own routes. | Add `restNamespace: "{namespace}"` to `WordPress.plugin`. |
| <a id="wphx7011"></a>`WPHX7011` | `WordPress.plugin` sets `restNamespace` but declares no routes. | Remove `restNamespace`. |
| <a id="wphx7012"></a>`WPHX7012` | The options of a declaration are not an object literal. | Write the options as an object literal in the call, such as `{example}`. |
| <a id="wphx7013"></a>`WPHX7013` | The project is compiled without the values that wphx passes to Haxe. | Build the project with `wphx build`, `wphx check` or `wphx test` instead of running `haxe` yourself. |
| <a id="wphx7014"></a>`WPHX7014` | The project's entry point class declares no `WordPress.plugin`. | Declare the plugin in `{entryPoint}`, such as `public static final definition = WordPress.plugin();`. |
| <a id="wphx7015"></a>`WPHX7015` | A check inside WordPressHx failed, which is a defect in WordPressHx and not in the plugin. | Report this message at https://github.com/fullofcaffeine/wordpresshx/issues. |
| <a id="wphx7016"></a>`WPHX7016` | A plugin header value is empty, has a space at one end, or contains `*/`. | Give `{field}` a non-empty value with no space at either end and without `*/`. |
| <a id="wphx7017"></a>`WPHX7017` | A plugin header value has a character outside printable ASCII. | Replace `{character}` in `{field}` with ASCII characters. |
| <a id="wphx7018"></a>`WPHX7018` | `WordPress.plugin` `version` is not a semantic version. | Set `version` to a version such as `1.0.0` or `1.0.0-beta.1`. |
| <a id="wphx7019"></a>`WPHX7019` | `WordPress.plugin` `namespace` is not a PHP namespace. | Set `namespace` to `{namespace}`. |
| <a id="wphx7020"></a>`WPHX7020` | Server code is in the markup package. | Move `{code}` out of `{markup}`. |
| <a id="wphx7021"></a>`WPHX7021` | Server code is in the editor package. | Move `{code}` out of `{editor}`. |
| <a id="wphx7022"></a>`WPHX7022` | A callback returns a value that WordPress ignores. | Change the return type of `{callback}` to `Void`. |
| <a id="wphx7023"></a>`WPHX7023` | An option that lists declarations, such as `hooks`, is not an array literal. | Write `{option}` as an array literal in the call, such as `{example}`. |
| <a id="wphx7024"></a>`WPHX7024` | An entry of an option that lists declarations is not one declaration call. | Write the entry as one call, such as `{example}`. |
| <a id="wphx7025"></a>`WPHX7025` | A declaration call is outside the `WordPress.plugin` option that lists it. | Move this `{call}` call into the `{option}` array of `WordPress.plugin`. |
| <a id="wphx7026"></a>`WPHX7026` | A callback is an anonymous function, a variable, a method of an `extern` class or another expression instead of a named static method. | Declare the callback as a named `public static function` and pass its name. |
| <a id="wphx7027"></a>`WPHX7027` | A callback is not `public`. | Declare it as `public static function {name}`. |
| <a id="wphx7028"></a>`WPHX7028` | A callback, its class, a settings class or an enum abstract in post meta or a block attribute has a modifier, such as `inline`, `private` or `@:native`, that keeps the generated code from using it by its name. | Remove `{modifier}` from the declaration of `{declaration}`. |
| <a id="wphx7029"></a>`WPHX7029` | The class of a callback, or a settings class, is not the main class of its module, the class named after its file. | Move the class `{class}` into its own file, `{file}`. |
| <a id="wphx7030"></a>`WPHX7030` | A callback, or its class, has type parameters. | Remove the type parameters from `{declaration}`. |
| <a id="wphx7031"></a>`WPHX7031` | A callback has the name of a method that the generated PHP declares itself, in any letter case, or a name that starts with `__`. | Rename `{method}`, such as to `{name}`. |
| <a id="wphx7032"></a>`WPHX7032` | Two different callbacks have one name in any letter case, and the generated PHP needs a method of that name for each. | Rename `{method}`, such as to `{name}`. |
| <a id="wphx7033"></a>`WPHX7033` | A callback takes more parameters than WordPress passes it. | Remove {parameters} from `{callback}`. |
| <a id="wphx7034"></a>`WPHX7034` | A callback parameter that the generated PHP always passes is optional. | Remove the `?` or the default value of `{parameter}`. |
| <a id="wphx7035"></a>`WPHX7035` | A callback parameter or a block attribute has the name of a PHP superglobal, which the generated PHP cannot use as a variable name. | Rename `{parameter}`, such as to `{name}`. |
| <a id="wphx7036"></a>`WPHX7036` | A callback parameter has another type than the value that WordPress passes in its place. | Change the type of `{parameter}` to `{type}`. |
| <a id="wphx7037"></a>`WPHX7037` | A callback that returns `ServerMarkup` is outside the markup package. | Move `{callback}` into `{markup}`. |
| <a id="wphx7038"></a>`WPHX7038` | A value that WordPress or another plugin passes in has the type `ServerMarkup`, which would trust unescaped HTML. | Change `ServerMarkup` to `String`. |
| <a id="wphx7039"></a>`WPHX7039` | A callback parameter or result is nullable where WordPress passes or takes a value that is never null. | Change `{type}` to `{inner}`. |
| <a id="wphx7040"></a>`WPHX7040` | A callback's parameter or return type is not written, and Haxe has not inferred it yet. | Write the parameter types and the return type of `{callback}`. |
| <a id="wphx7041"></a>`WPHX7041` | A value that WordPress passes to a callback, or takes back from it, has a type that the generated PHP cannot pass. | Change `{type}` to {choices}. |
| <a id="wphx7042"></a>`WPHX7042` | An enum abstract in a route's answer or a loader's result is over another type than `String` or `Int`. | Change the underlying type of `{abstract}` to `String` or `Int`. |
| <a id="wphx7043"></a>`WPHX7043` | An enum abstract in a route's answer, a loader's result, post meta or a block attribute converts `from` another type, so it can hold a value that is none of its constants. | Remove `from {type}` from `{abstract}`. |
| <a id="wphx7044"></a>`WPHX7044` | An enum abstract in a route's answer, a loader's result, post meta or a block attribute has a constant whose value is not a literal, or one in post meta or a block attribute has a constant without a value. | Write the value of `{constant}` as a literal, such as `{example}`. |
| <a id="wphx7045"></a>`WPHX7045` | An enum abstract in a route's answer, a loader's result, post meta or a block attribute has no constants. | Add a constant to `{abstract}`. |
| <a id="wphx7046"></a>`WPHX7046` | A record in a route's answer or body, or in a loader's result, has no fields. | Add a field to the record. |
| <a id="wphx7047"></a>`WPHX7047` | A record in a route's answer or a loader's result, or a record nested in a route's body, has an optional field. | Remove the `?` or `@:optional` of `{field}`. |
| <a id="wphx7048"></a>`WPHX7048` | A record in a route's answer or a loader's result has a property or a method. | Declare `{field}` as a plain `var` or `final` field. |
| <a id="wphx7049"></a>`WPHX7049` | A route's answer or body, or a loader's result, has a type that contains itself, directly or through a generic typedef that grows at each level. | Use a flat `Array` whose items name their parent by ID, instead of nesting `{type}` in itself. |
| <a id="wphx7050"></a>`WPHX7050` | A declaration or link that takes a class, such as `SettingsPage.of`, `PostTypes.of` or `SettingsPage.url`, is given something other than the name of a class. | Pass the class by its name, such as `{example}`. |
| <a id="wphx7051"></a>`WPHX7051` | A settings class, a block's attributes or context class, or a post type class is not declared as a `@:structInit final class`. | Declare it as `@:structInit final class {name}`. |
| <a id="wphx7052"></a>`WPHX7052` | A settings class, a block's attributes or context class, or a post type class extends a class, implements an interface or has type parameters. | Remove `{clause}` from `{class}`. |
| <a id="wphx7053"></a>`WPHX7053` | A settings class, a block's attributes or context class, a post type class or a form class has a method or a static member. | Move `{member}` to another class. |
| <a id="wphx7054"></a>`WPHX7054` | A settings class, a block's attributes or context class or a form class has no fields. | Add a field to `{class}`, such as `{example}`. |
| <a id="wphx7055"></a>`WPHX7055` | A field of a settings class, a block's attributes or context class, or a post type class is not `public final`. | Declare it as `public final {field}`. |
| <a id="wphx7056"></a>`WPHX7056` | A field of a settings class, a block's attributes or context class, or a post type class has a type that its setting, attribute, context value or post meta cannot hold. | Give `{field}` the type {choices}. |
| <a id="wphx7057"></a>`WPHX7057` | A field of a settings class, a block's attributes or context class, or a post type class has no default. | Write its default as the initializer, such as `{example}`. |
| <a id="wphx7058"></a>`WPHX7058` | The default of a field of a settings class, a block's attributes or context class, or a post type class is not a literal or an inline constant. | Write the default of `{field}` as a literal, such as `{example}`. |
| <a id="wphx7059"></a>`WPHX7059` | A render function, a settings page intro or an admin notice's message function in the markup package returns another type than exactly `ServerMarkup`. | Change the return type of `{function}` to `ServerMarkup`. |
| <a id="wphx7060"></a>`WPHX7060` | A declaration leaves out a required option, such as `edit` for a block or `title` for a sidebar. A meta panel can use its post type's singular label. | Add `{option}` to the options, such as `{example}`. |
| <a id="wphx7061"></a>`WPHX7061` | A callback or a settings class is declared outside the project's source roots, which wphx compiles and packages. | Use a function or class declared under `{root}` in place of `{declaration}`. |
| <a id="wphx7062"></a>`WPHX7062` | A declaration, such as `Hook.filter` or `Blocks.dynamicBlock`, is called without arguments. | Complete the call, such as `{example}`. |
| <a id="wphx7063"></a>`WPHX7063` | A block, sidebar or other declaration with required options is called without them. `Editor.metaPanel` takes its post type alone. | Pass the options as an object literal, such as `{example}`. |
| <a id="wphx7064"></a>`WPHX7064` | A path from the project root names a file of the project with other letter case than the file's name on disk, which a build on Linux does not find. | Write `"{path}"`. |
| <a id="wphx7065"></a>`WPHX7065` | Two constants of an enum abstract in post meta or a block attribute have one value, or values that differ only in letter case. | Give `{constant}` another word than `{other}`, or remove it. |
| <a id="wphx7066"></a>`WPHX7066` | A constant of an enum abstract in post meta or a block attribute has a character outside printable ASCII in its value. | Replace `{character}` in the value of `{constant}` with printable ASCII; its `@:label` is ASCII too, and a translation of the label gives the text with `{character}`. |
| <a id="wphx7067"></a>`WPHX7067` | A constant of an enum abstract in post meta or a block attribute has a value that starts or ends with a space. | Write the value of `{constant}` as `"{word}"`. |
| <a id="wphx7068"></a>`WPHX7068` | An entry of `externPhp` is not the path of a `.php` file, written from the project root. | Write the path from the project root to a PHP file that declares the functions or classes that your externs name, such as `"{example}"`. |
| <a id="wphx7101"></a>`WPHX7101` | A hook is registered or declared as an action when it is a filter, or as a filter when it is an action. | Replace `{used}` with `{other}`. |
| <a id="wphx7102"></a>`WPHX7102` | One callback is registered twice on one hook at one priority. | Remove this registration of `{callback}`. |
| <a id="wphx7103"></a>`WPHX7103` | A hook priority is not an `Int` literal or a `Priority` constant. | Replace `{priority}` with an `Int` literal or a `Priority` constant, such as `20` or `Priority.Late`. |
| <a id="wphx7104"></a>`WPHX7104` | A hook is registered or fired by something other than a hook field, such as a string or a local variable. | Replace `{hook}` with {reference}. |
| <a id="wphx7105"></a>`WPHX7105` | A hook field is not initialized with `Hook.declareAction` or `Hook.declareFilter` and a literal hook name. | Initialize `{field}` with a declaration that names the hook in quotes, such as `{example}`. |
| <a id="wphx7106"></a>`WPHX7106` | `Hook.declareAction` or `Hook.declareFilter` initializes a field whose type does not give the hook's contract. | Give the field the hook's contract as its type, such as `{example}`. |
| <a id="wphx7107"></a>`WPHX7107` | The name of a hook of the plugin is empty, has a character other than a lowercase letter, a digit, `_`, `/`, `-` or `.`, or has a `/`, `-` or `.` that is not between two of the others. | Rename the hook to `{name}`. |
| <a id="wphx7108"></a>`WPHX7108` | A declared hook is one that `_doing_it_wrong()` fires, a WordPress filter whose value is never a `String`, `Int` or `Bool`, or a WordPress hook with a `/`, `-` or `.` in its name. | Remove this declaration of `{hook}`. |
| <a id="wphx7109"></a>`WPHX7109` | A declared hook already has a contract in `Hooks`. | Use `{field}` in place of this declaration. |
| <a id="wphx7110"></a>`WPHX7110` | Two fields declare one hook. | Use `{first}` instead of `{second}`. |
| <a id="wphx7111"></a>`WPHX7111` | A hook contract is not a function type. | Write the contract as a function type, such as `{example}`. |
| <a id="wphx7112"></a>`WPHX7112` | An argument of a hook contract has no name. | Name each argument of the contract, such as `{example}`. |
| <a id="wphx7113"></a>`WPHX7113` | A hook contract has two arguments with one name. | Rename one of the two `{argument}` arguments. |
| <a id="wphx7114"></a>`WPHX7114` | An argument of a hook contract is optional. | Remove `{argument}` and the arguments after it from the contract. |
| <a id="wphx7115"></a>`WPHX7115` | A filter's contract takes no arguments, so it has no filtered value. | Add the filtered value as the first argument, such as `{example}`. |
| <a id="wphx7116"></a>`WPHX7116` | A filter's contract returns another type than its first argument, or an action's contract returns a value. | Change the result of the contract to `{type}`. |
| <a id="wphx7117"></a>`WPHX7117` | A filter callback does not take the filtered value as its first parameter. | Add `{parameter}` as the first parameter of `{callback}`. |
| <a id="wphx7118"></a>`WPHX7118` | A filter callback returns another type than the value it filters. | Change the return type of `{callback}` to `{type}`. |
| <a id="wphx7119"></a>`WPHX7119` | A declaration replaces the contract that `CoreHooks` gives a WordPress hook. | Use `{field}` in place of this declaration if its contract fits the plugin. |
| <a id="wphx7120"></a>`WPHX7120` | A declared WordPress hook has no contract in `CoreHooks`, because WordPress passes it values of other types than it documents. | Check that this contract fits every call of `{hook}`. |
| <a id="wphx7121"></a>`WPHX7121` | A hook registration names no callback. | Pass the public static method that WordPress calls as the second argument, such as `{example}`. |
| <a id="wphx7122"></a>`WPHX7122` | A callback is registered on two hooks that pass its parameters from different places, or on `PostTypes.afterSave` and another hook, post type or lifecycle option, and the generated plugin calls each method in one way. | Register a second method on `{hook}`, such as {method}. |
| <a id="wphx7123"></a>`WPHX7123` | A callback of `PostTypes.saved` or `PostTypes.afterSave` names its flag `creating`, or one of `PostTypes.restSaved` names it `update`, the flag of the other actions, which means the opposite. | Rename `{name}` to {flag}. |
| <a id="wphx7124"></a>`WPHX7124` | A hook is fired with fewer or more arguments than its contract lists. | Pass the arguments of the contract, `{arguments}`. |
| <a id="wphx7125"></a>`WPHX7125` | The plugin fires a hook that is not its own: one of WordPress, or one whose name does not start with the plugin's slug. | Declare a hook of the plugin {way}. |
| <a id="wphx7126"></a>`WPHX7126` | Code in the editor package fires a hook, but that code runs in the browser. | Fire the hook in server code, such as the handler of a route that the editor code calls. |
| <a id="wphx7127"></a>`WPHX7127` | The contract of a hook that the plugin fires has a `HookPost`, which only a callback receives. | Change `{argument}` in the contract of `{hook}` to an `Int`, and pass the post's ID. |
| <a id="wphx7128"></a>`WPHX7128` | A callback that returns `ServerMarkup` takes a `HookPost`. | Remove the parameter `{parameter}` from `{callback}`. |
| <a id="wphx7129"></a>`WPHX7129` | A declared hook of another plugin has a name with a character that a declaration cannot have yet, such as a capital letter or `=`. | Remove this declaration of `{hook}`, because another name would never fire. |
| <a id="wphx7201"></a>`WPHX7201` | A route call, such as `Rest.get`, is given one object in place of its path, permission and handler. | Pass the path, the permission and the handler as three arguments, such as `{example}`. |
| <a id="wphx7202"></a>`WPHX7202` | A route declares no permission, which WordPress requires of every route. | Pass `Public` or `UserCan` as the second argument, such as `{example}`. |
| <a id="wphx7203"></a>`WPHX7203` | A route declares no handler. | Pass the public static method that serves the route as the third argument, such as `{example}`. |
| <a id="wphx7204"></a>`WPHX7204` | A route path is not a `/` followed by literal text and values in braces, such as `{id}` or `{name:pattern}`. | Write the path as a `/` followed by literal text and values in braces, such as `{example}`. |
| <a id="wphx7205"></a>`WPHX7205` | A route path names one value twice. | Rename one of the two `{value}` values. |
| <a id="wphx7206"></a>`WPHX7206` | A value's own pattern in a route path names a group, but the value is itself the group. | Write `{group}` as `(?:` in the pattern of `{value}`. |
| <a id="wphx7207"></a>`WPHX7207` | A value's own pattern in a route path closes a group that it did not open, or leaves a group or a character class open. | Balance the brackets in the pattern of `{value}`, escaping a literal one such as `\)`. |
| <a id="wphx7208"></a>`WPHX7208` | A value's own pattern in a route path uses something that WordPress cannot match as one value, or PHP's PCRE refuses it. | Rewrite the pattern in `{path}` with characters, escapes such as `\xHH`, classes such as `[a-z-]`, `(?:...)` groups and quantifiers. |
| <a id="wphx7209"></a>`WPHX7209` | Two routes with the same method match the same requests, and WordPress calls only the first. | Remove this route, or give it a method or a path that the route above does not match. |
| <a id="wphx7210"></a>`WPHX7210` | A route that WordPress checks before another with the same method matches every request that the other matches, so WordPress never calls the other. | Declare `{route}` before `{other}`. |
| <a id="wphx7211"></a>`WPHX7211` | `php`, which the build runs to compile each route's own pattern as WordPress does, did not start or failed. | Put `php` 7.4 or later on the `PATH`. |
| <a id="wphx7212"></a>`WPHX7212` | `restNamespace` is not lowercase words joined by hyphens, a `/` and a version such as `v1`. | Set `restNamespace` to `{namespace}`. |
| <a id="wphx7213"></a>`WPHX7213` | `restNamespace` is a namespace in which WordPress registers its own routes. | Set `restNamespace` to `{namespace}`. |
| <a id="wphx7214"></a>`WPHX7214` | A route's permission is not `Public`, or `UserCan` with a `Capability` constant or a `Capability.custom` call, written in the route call. | Write the permission and its capability in the route call, such as `{example}`. |
| <a id="wphx7215"></a>`WPHX7215` | A capability name is not lowercase letters, digits and underscores that start with a letter. | Rename the capability to `{name}`. |
| <a id="wphx7216"></a>`WPHX7216` | A route's capability is one that every user has, that no user has, or that WordPress checks for one object. | Change the permission to {permission}. |
| <a id="wphx7217"></a>`WPHX7217` | A route path names a value that its handler takes no parameter for. | Add the parameter `{parameter}` to `{handler}`. |
| <a id="wphx7218"></a>`WPHX7218` | A route handler takes a parameter, before its settings, that its path does not name. | Add `{value}` to the path, such as `{path}`, or remove the parameter. |
| <a id="wphx7219"></a>`WPHX7219` | A route handler parameter has the name of a variable that the generated PHP of the route uses. | Rename `{parameter}` and its path value, such as to `{name}`. |
| <a id="wphx7220"></a>`WPHX7220` | A route handler returns something other than a record or an `Array`, which WordPress sends as a JSON object or array. | Change the return type of `{handler}` to a record, such as `{example}`. |
| <a id="wphx7221"></a>`WPHX7221` | A route's answer holds a settings object, which the route would send to anyone it answers. | Replace `{field}` with fields that hold only the settings the route needs. |
| <a id="wphx7222"></a>`WPHX7222` | The handler of a `GET` route takes a JSON `body`, which a `GET` request does not send. | Declare the route with `Rest.post`, or another write call. |
| <a id="wphx7223"></a>`WPHX7223` | A route handler's `body` is not a record, which the JSON object of the request fills. | Change the type of `body` in `{handler}` to a record of the fields that the request sends, such as `{example}`. |
| <a id="wphx7224"></a>`WPHX7224` | A route handler takes a record parameter that is not named `body` or `query`, the names that receive the JSON body and the query string. | Rename `{parameter}` to `{name}`. |
| <a id="wphx7225"></a>`WPHX7225` | A route handler takes its `body` before a path value. | Move `body` after `{value}`. |
| <a id="wphx7226"></a>`WPHX7226` | A field of a route's JSON body has the name of a path value, so WordPress checks it against the path value's schema. | Rename the field `{field}` of the body record. |
| <a id="wphx7227"></a>`WPHX7227` | A write route's handler takes a record parameter beside `body`, but a request sends one JSON body. | Move the fields of `{parameter}` into the record of `body`. |
| <a id="wphx7228"></a>`WPHX7228` | A route's path has a value named `body` or `query`, a name that receives the JSON body or the query string, and its handler takes a record parameter. | Rename the path value `{value}` and its parameter, such as to `{name}`. |
| <a id="wphx7229"></a>`WPHX7229` | A route handler's `body` or `query` is a record without fields. | Remove `{parameter}`, or add a field to its record. |
| <a id="wphx7230"></a>`WPHX7230` | A route handler's `query` is not a record, whose fields the query string fills. | Change the type of `query` in `{handler}` to a record of the values that the query string sends, such as `{example}`. |
| <a id="wphx7231"></a>`WPHX7231` | A field of a route's `query` has a type that WordPressHx does not read from a query string yet, such as a list or a `Float`. | Change `{field}` to a `String`, `Int`, `Bool` or enum abstract; for a list, take one `String` such as `?{field}=1,2` and split it in the handler. |
| <a id="wphx7232"></a>`WPHX7232` | A field of a route's `query` has the name of a path value, and WordPress checks both values of that name against one schema. | Rename the field `{field}` of the query record, such as to `{name}`. |
| <a id="wphx7233"></a>`WPHX7233` | A field of a route's `query` has the name of a field of its JSON body, so WordPress checks the body field against the query value's schema. | Rename the field `{field}` of the query record or of the body record. |
| <a id="wphx7234"></a>`WPHX7234` | A field of a route's `query` has a name that WordPress reads from the query string itself. | Rename the field `{field}`, such as to `{name}`. |
| <a id="wphx7235"></a>`WPHX7235` | The `@:default` of a field of a route's `query` is not one value of the field's type, written as a literal or, for an enum abstract, as the name of a constant. | Write the default of `{field}` as one value of its type, such as `{example}`. |
| <a id="wphx7236"></a>`WPHX7236` | A field of a route's `query` has a `@:default` and is optional, but the handler reads its default whenever the request leaves it out. | Remove the `?` of `{field}`, or remove its `@:default` to read null. |
| <a id="wphx7237"></a>`WPHX7237` | A route handler takes its `query` before a path value or after its `body`. | Move `query` {place}. |
| <a id="wphx7238"></a>`WPHX7238` | A route handler takes a record parameter beside `query`, but a request has one query string. | Move the fields of `{parameter}` into the record of `query`. |
| <a id="wphx7239"></a>`WPHX7239` | A field of a route's JSON body has a `@:default`, or `@default` without the colon, which only a field of its `query` takes. | Remove the default of `{field}`. |
| <a id="wphx7240"></a>`WPHX7240` | A field of a route's `query` has `@default` metadata without the colon of `@:default`, which WordPressHx does not read, so the field stays required. | Write `{metadata}`. |
| <a id="wphx7241"></a>`WPHX7241` | `Capability.custom` names a role or a user level, not a capability. | Write `{capability}`. |
| <a id="wphx7242"></a>`WPHX7242` | `Capability.custom` names a capability that is one letter or swap away from one of WordPress's own. | If you mean WordPress's, write `{capability}`; if it is a capability of your own, give it a more distinct name, such as `{example}`. |
| <a id="wphx7243"></a>`WPHX7243` | Two routes with the same method differ only in the patterns of their path values, so the REST client would have one name for both. | Rename a value of `{path}` and its handler parameter in one of the two routes. |
| <a id="wphx7244"></a>`WPHX7244` | `Rest.use` or `Rest.call` is in server code, but only the editor package sends requests. | Call `{handler}` itself, or move this code into the editor package. |
| <a id="wphx7245"></a>`WPHX7245` | `Rest.use` or `Rest.call` names a method that serves no route of the plugin. | Add a route for `{handler}` to `routes` of `WordPress.plugin`, or name the handler of a route. |
| <a id="wphx7246"></a>`WPHX7246` | `Rest.use` or `Rest.call` names a handler that serves more than one route. | Give the route that this code calls a handler of its own, which may call `{handler}`. |
| <a id="wphx7247"></a>`WPHX7247` | `Rest.use` or `Rest.call` gives a value that the route does not take. | Rename `{value}` to {choice}, or remove it. |
| <a id="wphx7248"></a>`WPHX7248` | `Rest.use` or `Rest.call` gives a value to a route that takes none. | Remove `{value}`, or give the handler a parameter for it. |
| <a id="wphx7249"></a>`WPHX7249` | `Rest.use` or `Rest.call` is given something else than a record for the route's values. | Write the values as a record, such as `{record}`. |
| <a id="wphx7250"></a>`WPHX7250` | The answer of a `Rest.call` is not used, so a failure would pass unseen. | Add `.then(answered, failed)`, with one function for the answer and one for the error. |
| <a id="wphx7251"></a>`WPHX7251` | `Rest.use` or `Rest.call` is given a variable or another expression in place of a route's handler. | Pass the method that the route names, such as `Recipes.find`, by its name. |
| <a id="wphx7252"></a>`WPHX7252` | `Rest.get` or another route declaration is in browser code. | Call a route by its handler: `Rest.use(Recipes.find, {id: 7})` in a component to read, or `Rest.call` in an event handler. |
| <a id="wphx7261"></a>`WPHX7261` | A route's ability has no `name`, `label` or `description`, by which people and agents find and choose it. | Add `{option}`: {what}. |
| <a id="wphx7262"></a>`WPHX7262` | The `label` or `description` of a route's ability is empty, has a space at one end, a control character, or a `printf` placeholder such as `%s` or the `% d` of `100% done`. | Write `{option}` as one line of text without a space at either end, and a percent sign as a word, such as `100 percent done`. |
| <a id="wphx7263"></a>`WPHX7263` | The `name` of a route's ability is not lowercase words joined by hyphens. | Rename it to `{name}`; the plugin's slug is added in front. |
| <a id="wphx7264"></a>`WPHX7264` | The abilities of two routes have one name, and WordPress registers only the first. | Give one of the two abilities another `name`. |
| <a id="wphx7265"></a>`WPHX7265` | The ability of a `Public` route sets `showInRest` or `showInMcp`, which would let agents call it without a permission check. | Remove `{option}`, or give the route a permission such as `UserCan(Read)`, which also closes the route to visitors. |
| <a id="wphx7266"></a>`WPHX7266` | The ability of a `GET` route sets `destructive`, but WordPress treats it as one that only reads. | Remove `destructive`, or declare the route with a write call such as `Rest.delete`. |
| <a id="wphx7267"></a>`WPHX7267` | `showInRest`, `showInMcp`, `destructive` or `idempotent` of a route's ability is not the literal `true` or `false`. | Write `{option}: true` or `{option}: false`. |
| <a id="wphx7301"></a>`WPHX7301` | A settings class is listed twice in `settings`. | Remove this `{entry}` entry. |
| <a id="wphx7302"></a>`WPHX7302` | A settings class after the first is named only `Settings`, so its page slug adds nothing to the plugin slug. | Rename `{class}` after what its page holds, such as `AdvancedSettings` for the page slug `{slug}`. |
| <a id="wphx7303"></a>`WPHX7303` | A settings class's name gives a page slug with a character other than a lowercase letter, a digit or a hyphen. | Rename `{class}` to `{name}`. |
| <a id="wphx7304"></a>`WPHX7304` | The plugin slug, which is the slug of the first settings page and the start of every option, is a name that WordPress uses for its own settings. | Set `projectId` in `wordpress-hx.json` to `{slug}`. |
| <a id="wphx7305"></a>`WPHX7305` | Two settings classes give one page slug. | Rename `{class}`, such as to `{name}`. |
| <a id="wphx7306"></a>`WPHX7306` | A settings page has no `title`, and the plugin name, its title by default, is not text that a title can hold. | Give the page a title, such as `SettingsPage.of({class}, {title: "{text}"})`. |
| <a id="wphx7307"></a>`WPHX7307` | Two settings pages have one title. | Give `{class}` another title, such as `title: "{text}"`. |
| <a id="wphx7308"></a>`WPHX7308` | A settings page title, a field label, or a post type's or taxonomy's `singular` or `plural` is empty, has a space at one end, has more than 100 characters, or has a character other than an ASCII letter, a digit, a space or one of `. , : ; ! ? ( ) ' _ / -`. | Write it as `"{text}"`. |
| <a id="wphx7309"></a>`WPHX7309` | A settings page sets `load` but no `intro`, the only function that takes what `load` returns. | Remove `load`. |
| <a id="wphx7310"></a>`WPHX7310` | A settings class shares its module with another type. | Move `{type}` into its own file, `{file}`. |
| <a id="wphx7311"></a>`WPHX7311` | A settings class declares its own constructor. | Remove the constructor of `{class}`. |
| <a id="wphx7312"></a>`WPHX7312` | A settings field has metadata other than `@:label` and `@:option`. | Rename `{metadata}` to {choice}, or remove it. |
| <a id="wphx7313"></a>`WPHX7313` | A settings, post meta or block context field has `@:label`, `@:option` or `@:key` twice. | Remove one of the two `{metadata}`. |
| <a id="wphx7314"></a>`WPHX7314` | A settings or post meta field name has a digit, two capitals in a row or a character other than a letter, or does not start with a lowercase letter. | Rename `{field}` to `{name}`. |
| <a id="wphx7315"></a>`WPHX7315` | The `String` default of a setting or a post meta field has a character outside printable ASCII. | Replace `{character}` in the default of `{field}` with printable ASCII characters. |
| <a id="wphx7316"></a>`WPHX7316` | A setting's option name is not the plugin's option prefix followed by lowercase letters, digits and `_`, at most 191 characters in all. | Name the option of `{field}` with `@:option("{option}")`. |
| <a id="wphx7317"></a>`WPHX7317` | A setting stores an option that WordPress itself uses. | Store `{field}` in another option, such as with `@:option("{option}")`. |
| <a id="wphx7318"></a>`WPHX7318` | Two settings fields store one option. | Store `{field}` in another option, such as with `@:option("{option}")`. |
| <a id="wphx7319"></a>`WPHX7319` | A `sanitize` option is not an object literal that maps fields to methods. | Write `sanitize` as an object literal, such as `{example}`. |
| <a id="wphx7320"></a>`WPHX7320` | A `sanitize` option names a field that its class does not have. | Rename `{field}` to {choice}, or remove it. |
| <a id="wphx7321"></a>`WPHX7321` | A sanitize callback takes no parameter for the submitted value. | Add `{parameter}` as the parameter of `{callback}`. |
| <a id="wphx7322"></a>`WPHX7322` | A sanitize callback returns another type than the setting or post meta value it sanitizes. | Change the return type of `{callback}` to `{type}`. |
| <a id="wphx7323"></a>`WPHX7323` | A settings page intro does not take exactly the page's settings class and then, when the page has `load`, what `load` returns. | Change the parameters of `{callback}` to `{parameters}`. |
| <a id="wphx7324"></a>`WPHX7324` | A callback takes a value that WordPress passes after a settings parameter. | Move `{parameter}` before `{settings}`. |
| <a id="wphx7325"></a>`WPHX7325` | A callback takes an object whose class is not a settings class that `WordPress.plugin` lists. | Change the type of `{parameter}` to {choice}. |
| <a id="wphx7326"></a>`WPHX7326` | A callback takes one settings class twice. | Remove `{parameter}` from `{callback}`. |
| <a id="wphx7327"></a>`WPHX7327` | `SettingsPage.url` names a class that `settings` of `WordPress.plugin` does not list, so no settings page has that URL. | Add `SettingsPage.of({class})` to `settings`. |
| <a id="wphx7351"></a>`WPHX7351` | One message function is listed twice in `notices`. | Remove the second `AdminNotice.of({function})`, and add its screens to the first one's `screens`. |
| <a id="wphx7352"></a>`WPHX7352` | An admin notice's message function outside the markup package returns another type than exactly `String`. | Change the return type of `{function}` to `String`, or move it into `{markup}` and return `ServerMarkup`. |
| <a id="wphx7353"></a>`WPHX7353` | An admin notice's `type` names a type that `NoticeType` does not have. | Rename `{name}` to {choice}. |
| <a id="wphx7354"></a>`WPHX7354` | An admin notice's `type` is not a `NoticeType` constant written in the call. | Write the type as a constant in the call, such as `type: {constant}`. |
| <a id="wphx7355"></a>`WPHX7355` | An admin notice's `dismissible` is not the literal `true` or `false`. | Write `dismissible: true` or `dismissible: false`. |
| <a id="wphx7356"></a>`WPHX7356` | An admin notice's `capability` is not a `Capability` constant or a `Capability.custom` call written in the call. | Write the capability in the call, such as `capability: ManageOptions`. |
| <a id="wphx7357"></a>`WPHX7357` | An admin notice's `capability` is one that every user has, that no user has, or one that is about one post or user. | Give the notice a capability that some users have and that is not about one post or user, such as `capability: ManageOptions`, or remove `capability` to show it to every user. |
| <a id="wphx7358"></a>`WPHX7358` | An admin notice's `screens` is not an array literal. | Write `screens` as an array literal, such as `{example}`. |
| <a id="wphx7359"></a>`WPHX7359` | An admin notice's screen is a string, a type conversion or another expression instead of `Dashboard`, `Plugins` or a settings class written directly. | Replace `{screen}` with {choice}. |
| <a id="wphx7360"></a>`WPHX7360` | An admin notice's `screens` names one screen twice. | Remove the second `{screen}`. |
| <a id="wphx7361"></a>`WPHX7361` | An admin notice's `screens` is empty, so the notice would show on no screen. | Name a screen, such as `screens: [Dashboard]`, or remove `screens` to show the notice on every admin screen. |
| <a id="wphx7362"></a>`WPHX7362` | An admin notice's message function has no letter or digit in its name. | Rename `{function}`, such as to `{name}`. |
| <a id="wphx7363"></a>`WPHX7363` | Two message functions give their notices the same HTML id, as `greetingNotice` and `greeting_notice` do. | Rename `{function}`, such as to `{name}`. |
| <a id="wphx7364"></a>`WPHX7364` | An admin notice's screen names a class that `settings` of `WordPress.plugin` does not list. | Add `SettingsPage.of({class})` to `settings`. |
| <a id="wphx7365"></a>`WPHX7365` | A settings class named `Dashboard` or `Plugins` is written in `screens` by a name that also names WordPress's own screen. | Replace `{screen}` with {choice}. |
| <a id="wphx7380"></a>`WPHX7380` | An admin page names no `capability`. | Name the capability that a user needs, such as `capability: EditOthersPosts`. |
| <a id="wphx7381"></a>`WPHX7381` | The `capability` of an admin page or an action is not a `Capability` constant or a `Capability.custom` call written in the call. | Write the capability in the call, such as `capability: ManageOptions`. |
| <a id="wphx7382"></a>`WPHX7382` | The `capability` of an admin page or an action is one that every user has, that no user has, or one that is about one post, user or other object. | Name a capability that some users have and that is not about one object, such as `capability: EditOthersPosts`. |
| <a id="wphx7383"></a>`WPHX7383` | The class of an admin page's body function gives the page the slug of another admin page or of a settings page. | Move `{function}` into a class of another name, such as `{name}`. |
| <a id="wphx7384"></a>`WPHX7384` | An admin page's body takes no parameter and the page has no `load`. | Add `load` to the page, and take what it returns as the parameter of `{function}`. |
| <a id="wphx7385"></a>`WPHX7385` | An admin page's body does not take what `load` returns as its first parameter. | Add `{parameter}` as the first parameter of `{function}`. |
| <a id="wphx7386"></a>`WPHX7386` | An admin page's action does not take a form class first. | Give `{function}` a form class as its first parameter, such as `form:Reschedule`, a `@:structInit final class` with a field for each value the form sends. |
| <a id="wphx7387"></a>`WPHX7387` | An admin page's action returns something other than an `ActionResult`. | Change the return type of `{function}` to `wordpresshx.ActionResult`. |
| <a id="wphx7388"></a>`WPHX7388` | Two actions take one form class. | Give `{function}` a form class of its own. |
| <a id="wphx7389"></a>`WPHX7389` | A field of a form class is not `public final`, has a default, or has a type other than `String`, `Int`, `Bool` or `PostOf` a post type class. | Declare the field as `{field}`. |
| <a id="wphx7390"></a>`WPHX7390` | A field of a form class is named `action`, or is not a lowercase letter and then letters and digits. | Rename `{field}`, such as to `{name}`. |
| <a id="wphx7391"></a>`WPHX7391` | `AdminPage.action` names a class that no action of an admin page takes. | Add the function that takes `{class}` to the `actions` of an `AdminPage.of`. |
| <a id="wphx7392"></a>`WPHX7392` | Two form classes give their actions one name, which comes from the class name. | Rename the class `{class}`, such as to `{name}`. |
| <a id="wphx7393"></a>`WPHX7393` | A field of a form class is a `PostOf` a class that `postTypes` of `WordPress.plugin` does not declare. | Add `PostTypes.of({class})` to `postTypes`. |
| <a id="wphx7394"></a>`WPHX7394` | An entry of `actions` in braces has no `run` or no `capability`. | Write the entry as `{entry}`. |
| <a id="wphx7401"></a>`WPHX7401` | A dynamic block's render function returns something other than one element. | Wrap what this `return` gives in one element, such as `<section>...</section>`, or return `Markup.empty()` to render nothing. |
| <a id="wphx7402"></a>`WPHX7402` | `Blocks.deprecated` is called outside the `deprecations` of a `Blocks.staticBlock`. | Move this `Blocks.deprecated` call into the `deprecations` array of the `Blocks.staticBlock` whose earlier saved form it describes. |
| <a id="wphx7403"></a>`WPHX7403` | A static block sets `render`, `load` or `context`, or a dynamic block sets `save` or `deprecations`, which only the other kind of block takes. | Remove `{option}`. |
| <a id="wphx7404"></a>`WPHX7404` | Two blocks have one name, one part after the `/`, which names their directory, or names that give the generated PHP one render method. | Give this block another name, such as `name: "{name}"`. |
| <a id="wphx7405"></a>`WPHX7405` | A block name is not a namespace and a name joined by one `/`, each a lowercase letter followed by lowercase letters, digits or hyphens. | Name the block with `name: "{name}"`. |
| <a id="wphx7406"></a>`WPHX7406` | A block name is in the namespace `core`, which belongs to WordPress's own blocks. | Name the block with `name: "{name}"`. |
| <a id="wphx7407"></a>`WPHX7407` | An attribute of a dynamic block has the name of a variable that the generated PHP of its render function uses itself. | Rename `{field}`, such as to `{name}`. |
| <a id="wphx7408"></a>`WPHX7408` | A dynamic block's render function does not take the block's attributes class first and then, when the block has them, its context class, its inner content and what `load` returns, in that order. | Change the parameters of `{callback}` to start with `{parameters}`. |
| <a id="wphx7409"></a>`WPHX7409` | A block declaration reads a local variable of the code around `WordPress.plugin`, which the browser script that registers the block does not have. | Replace `{local}` with a static field or a literal. |
| <a id="wphx7410"></a>`WPHX7410` | A block's `style` is not the path of a `.css` file in one of the project's asset roots, written from the project root. | Set `style` to the path of the block's stylesheet from the project root, such as `"{example}"`. |
| <a id="wphx7411"></a>`WPHX7411` | A dynamic block's render function takes, after the attributes, a class that holds WordPress's own context values, such as `postId`, but the block names no `context`. | Add `context: {class}` to the options of `{declaration}`. |
| <a id="wphx7412"></a>`WPHX7412` | A field of a block's context class is named like one of WordPress's own context values, `postId`, `postType` or `queryId`, but not exactly. | Rename `{field}` to `{name}`. |
| <a id="wphx7413"></a>`WPHX7413` | A block sets `usesContext`, which wphx writes from the block's context class. | Replace it with `context: <a class whose fields are the context names>`, such as `context: {example}`. |
| <a id="wphx7414"></a>`WPHX7414` | A block context key is missing, repeated or not namespaced. | Give each provided field its own namespaced key, such as `@:key("acme/tone")`. |
| <a id="wphx7415"></a>`WPHX7415` | A field named for a WordPress context value sets its own key. | Remove `@:key` to read the WordPress value or rename the field to read a different value. |
| <a id="wphx7416"></a>`WPHX7416` | A block provides a context field without a matching stored attribute. | Provide `{field}` from a saved `{type}` attribute of the same name. |
| <a id="wphx7417"></a>`WPHX7417` | An edit view takes a second parameter other than its block's required context class. | Take `context:{class}` after the edit props or remove the second parameter. |
| <a id="wphx7418"></a>`WPHX7418` | An edit view's context class declares a constructor that can change the values WordPress gives it. | Remove the constructor of `{class}` so that the editor uses the declared fields directly. |
| <a id="wphx7501"></a>`WPHX7501` | A loader's result holds an abstract other than an enum abstract, such as `ServerMarkup` or `KsesHtml`, which markup would trust without checking it again. | Change `{type}` to `{underlying}`. |
| <a id="wphx7502"></a>`WPHX7502` | A loader returns `Void`, one value, or an `Array` of something other than records or `String` values, where markup takes a record, an `Array` of records or an `Array<String>`. | Change the return type of `{loader}` to a record, an `Array` of records or `Array<String>`, such as `{example}`. |
| <a id="wphx7503"></a>`WPHX7503` | A record in a loader's result has a field that holds a record or an `Array`. | Replace `{field}` with fields of type `String`, `Int`, `Bool` or an enum abstract over `String` or `Int`. |
| <a id="wphx7601"></a>`WPHX7601` | Server code uses a module of the editor package, which runs in the browser, or browser code uses a module of the markup package. | Move `{module}` out of `{package}`, next to the entry point class. |
| <a id="wphx7602"></a>`WPHX7602` | A block view, a view script function or an `Editor` entry names a member of a class outside the editor package, which holds the plugin's browser code. | Move `{member}` into `{editor}`. |
| <a id="wphx7603"></a>`WPHX7603` | A sidebar name is not two or more words of lowercase letters and digits joined by hyphens, starting with a letter. | Name the sidebar with `name: "{name}"`. |
| <a id="wphx7604"></a>`WPHX7604` | Two sidebars have one name. | Give this sidebar another name, such as `name: "{name}"`. |
| <a id="wphx7605"></a>`WPHX7605` | Two `Editor.store` or two `Editor.onLoad` entries name one member. | Remove this `{entry}` entry. |
| <a id="wphx7606"></a>`WPHX7606` | A sidebar or meta panel title is empty, has more than 100 characters, has a line break or another control character, or has a space at one end. | Write it as `"{text}"`. |
| <a id="wphx7607"></a>`WPHX7607` | A sidebar's `postTypes` is not an array literal. | Write `postTypes` as an array literal of post type names, such as `{example}`. |
| <a id="wphx7608"></a>`WPHX7608` | A sidebar's `postTypes` lists no post type, where leaving it out shows the sidebar in every block editor. | Remove `postTypes`. |
| <a id="wphx7609"></a>`WPHX7609` | A post type name is not a lowercase letter followed by up to 19 lowercase letters, digits or underscores. | Rename the post type to `{name}`. |
| <a id="wphx7610"></a>`WPHX7610` | A sidebar's `postTypes` lists one post type twice. | Remove one of the two `{postType}` entries. |
| <a id="wphx7611"></a>`WPHX7611` | A sidebar's `postTypes` names one of the plugin's own post types by its name in quotes, which a renamed class or a changed `name` does not follow. | Write the post type class `{class}` in place of the name. |
| <a id="wphx7612"></a>`WPHX7612` | A meta panel names a post type whose class has no fields, so it has no meta to edit. | Add a field to `{class}`, or remove this `Editor.metaPanel` entry. |
| <a id="wphx7613"></a>`WPHX7613` | A meta panel names a post type without `Editor` in its `supports`, whose posts WordPress opens in the classic editor, which shows no panels. | Add `Editor` to the `supports` of `PostTypes.of({class})`. |
| <a id="wphx7614"></a>`WPHX7614` | A meta panel names `Post` or `Page`, whose meta the plugin does not declare. | Name {choice}. |
| <a id="wphx7615"></a>`WPHX7615` | Two meta panels name one post type. | Remove this `{entry}` entry. |
| <a id="wphx7616"></a>`WPHX7616` | A sidebar has the editor plugin name of a meta panel of the plugin. | Give the sidebar another name, such as `name: "{name}"`. |
| <a id="wphx7617"></a>`WPHX7617` | A meta panel sets `postTypes`, which only a sidebar takes, or another option beside its `title` and `controls`. | Remove `{option}`: {reason}. |
| <a id="wphx7618"></a>`WPHX7618` | A meta panel's control is not a component that takes the `MetaControl` of its field's type and returns a node. | Change `{control}` to take `control:MetaControl<{type}>` and return `BrowserNode`. |
| <a id="wphx7619"></a>`WPHX7619` | A meta panel's `controls` hides every field, so the panel would show nothing. | Remove this `{entry}` entry. |
| <a id="wphx7620"></a>`WPHX7620` | A meta panel's `controls` is not an object literal that maps fields to `Hidden` or a control. | Write `controls` as an object literal, such as `{example}`. |
| <a id="wphx7621"></a>`WPHX7621` | An `@:jsRequire` names a file by a relative path, or a file that is missing, is not TypeScript or is not in a source root. | Write the path of the `.ts` or `.tsx` file from the project root, such as `@:jsRequire("{path}", ...)`. |
| <a id="wphx7622"></a>`WPHX7622` | An `@:jsRequire` names a webpack loader, a web address or other text that is neither a file of the project nor an npm package. | Name a `.ts` or `.tsx` file of the project by its path from the project root, or an npm package by its name. |
| <a id="wphx7623"></a>`WPHX7623` | A sidebar or a meta panel names a post type with `hiddenFromVisitors`, whose posts WordPress opens in the classic editor, which shows neither. | Remove {entry}. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead. |
| <a id="wphx7701"></a>`WPHX7701` | Code outside the markup package uses a module of it, other than in a registration of `WordPress.plugin`. | Use `{module}` only in a `WordPress.plugin` registration, or move what this code needs out of `{markup}`. |
| <a id="wphx7702"></a>`WPHX7702` | Code in the markup package uses `wordpresshx.api`, directly or through other project code, but markup only renders the values it is given. | Call `{api}` in a loader instead, and take what it returns as a parameter of the render function or intro. |
| <a id="wphx7703"></a>`WPHX7703` | `SettingsPage.url`, `PostTypes.listUrl` or `PostTypes.newUrl` is called outside the markup package, the only code that writes the link it gives into HTML. | Move this `{call}` call into a function of `{markup}`. |
| <a id="wphx7704"></a>`WPHX7704` | Code in the markup package writes with `Posts`, directly or through other project code, but markup only renders the values it is given. | Move the write out of the code that markup calls, to the action of a form, a write route or a hook callback. |
| <a id="wphx7705"></a>`WPHX7705` | A text in the markup package has a `PostDate` in it, which would show the visitor the date in UTC. | Let the loader give the markup a text of the date, such as a field `day: post.date.formatDate()` in the record that it returns. |
| <a id="wphx7706"></a>`WPHX7706` | Code in the markup package fires a hook, directly or through other project code, but markup only renders the values it is given. | Fire the hook in a loader or a hook callback, and give the markup what a filter returns as a value of the loader's record. |
| <a id="wphx7801"></a>`WPHX7801` | `keepDataOnUninstall` is not the literal `true` or `false`. | Write `keepDataOnUninstall: true` or `keepDataOnUninstall: false`. |
| <a id="wphx7802"></a>`WPHX7802` | `keepDataOnUninstall` is set, but the plugin has no settings to keep. | Remove `keepDataOnUninstall`. |
| <a id="wphx7803"></a>`WPHX7803` | The `onUninstall` callback takes parameters. | Remove the parameters of `{callback}`. |
| <a id="wphx7851"></a>`WPHX7851` | `tr` or `trn` runs where a class loads, before WordPress may load translations. | Move the `{function}` call into a hook callback, route handler or render function. |
| <a id="wphx7852"></a>`WPHX7852` | A translated text holds more values than `tr` takes. | Split the text into two texts. |
| <a id="wphx7853"></a>`WPHX7853` | The count of `trn` is not an `Int`. | Pass an `Int` as the count, such as `items.length`. |
| <a id="wphx7854"></a>`WPHX7854` | The count of `trn` may be null. | Pass `{count} ?? 0` as the count. |
| <a id="wphx7855"></a>`WPHX7855` | An option of `tr` or `trn` is empty or has a line break. | Write the option as one line of text, such as `{example}`. |
| <a id="wphx7856"></a>`WPHX7856` | A comment for translators contains `*/`. | Remove `*/` from the comment. |
| <a id="wphx7857"></a>`WPHX7857` | A translated text holds a value that is not a name or a field read. | Assign `{value}` to a local first, such as `final value = {value};`, and write `$value` in the text. |
| <a id="wphx7858"></a>`WPHX7858` | A translated text contains a line break or another control character. | Remove `{character}` from the text; translate each line as its own text. |
| <a id="wphx7859"></a>`WPHX7859` | A translated text contains a `printf` conversion such as `%s`. | Replace `{conversion}` with a value written as `$name`. |
| <a id="wphx7860"></a>`WPHX7860` | A translated text holds only values and no words. | Print the value without `{function}`. |
| <a id="wphx7861"></a>`WPHX7861` | A value in a translated text may be null. | Read the value into a local with a default first, such as `{example}`, and write that local in the text. |
| <a id="wphx7862"></a>`WPHX7862` | A value in a translated text is a `Float`. | Format `{value}` as a `String` first, such as `final text = Std.string(Math.round({value} * 100) / 100);`, and write `$text`. |
| <a id="wphx7863"></a>`WPHX7863` | A value in a translated text is neither a `String` nor an `Int`. | Convert `{value}` to a `String` or an `Int` in a local first, and write that local in the text. |
| <a id="wphx7864"></a>`WPHX7864` | A static block's save view translates its text. | Make the text the default of a block attribute, and print that attribute in the save view. |
| <a id="wphx7865"></a>`WPHX7865` | A value in a translated text is HTML or a URL. | Print `{value}` in the markup outside the translated text, such as `{example}`. |
| <a id="wphx7901"></a>`WPHX7901` | A test module's main type is not a class. | Declare `{module}` as a class with public static test functions. |
| <a id="wphx7902"></a>`WPHX7902` | A test compile reads a value of an `extern enum abstract`, which the target does not have. | Put the code that reads it between `#if !{target}` and `#end`. |
| <a id="wphx7920"></a>`WPHX7920` | `Posts.find` is not given exactly one thing to find a post by: its id, its slug or a post meta value. | Write an id, or one key such as `{example}`. |
| <a id="wphx7921"></a>`WPHX7921` | `Category` or `Tag`, a taxonomy of WordPress's posts, is named with another post type, which does not have it. | Declare a taxonomy for `{postType}` with `Taxonomies.of`, and name its class. |
| <a id="wphx7922"></a>`WPHX7922` | The `date` of a write is a text or a Haxe `Date`, and not a `PostDate`, which says whose clock it is on. | Write {choice}. |
| <a id="wphx7923"></a>`WPHX7923` | A write sets the `parent` of a post, or a list asks for one, but the post type is not hierarchical. | Remove `parent`; only a `Page` has one, and a post type with `hierarchical: true` in its `PostTypes.of`. |
| <a id="wphx7924"></a>`WPHX7924` | A write sets the featured image of a post, or a read asks for it, but the post type has none. | Remove the featured image, or add `Thumbnail` to the `supports` of `PostTypes.of({class})`. |
| <a id="wphx7925"></a>`WPHX7925` | `Posts.get` or `Posts.query` is called, which `Posts.find` and `Posts.list` replace. | Write {read}. |
| <a id="wphx7926"></a>`WPHX7926` | The `with` of a read is not an array literal, so the compiler does not know which fields the posts have. | Write the list in the call, such as `with: [Author, FeaturedImage(Medium)]`. |
| <a id="wphx7927"></a>`WPHX7927` | The `with` of a read lists something that is no `PostPart`, or a `FeaturedImage` without its size. | Replace `{part}` with {choice}. |
| <a id="wphx7928"></a>`WPHX7928` | The `with` of a read lists a part twice. | Remove one `{part}`. |
| <a id="wphx7929"></a>`WPHX7929` | `Posts.listAll` sets `perPage` or `page`, but it gives every post, not a page of them. | Remove `{option}`, or call `{list}` for one page. |
| <a id="wphx7930"></a>`WPHX7930` | A list of `ids` sets `order` without `orderBy`, but such a list keeps the order of the IDs. | Remove `order`, or add what to sort by, such as `orderBy: Title`. |
| <a id="wphx7931"></a>`WPHX7931` | A post type with `hiddenFromVisitors` sets an option that only a post type with pages has: `urlSlug`, `hasArchive`, or `Comments` or `Trackbacks` in `supports`; or a taxonomy only of such post types sets `urlSlug`. | Remove `{option}`. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead. |
| <a id="wphx7932"></a>`WPHX7932` | Code reads the `link` of a post whose type has `hiddenFromVisitors`, so that it has no page. | Remove `{link}`. Only if every visitor may read these posts, remove `hiddenFromVisitors` instead. |
| <a id="wphx7933"></a>`WPHX7933` | `PostTypes.restSaved` names a post type with `hiddenFromVisitors`, which WordPress's REST API never saves. | Write `PostTypes.afterSave({class})`, which runs after every save. If the callback takes `creating`, rename it to `update` and reverse its test: `update` is false for a new post. |
| <a id="wphx7934"></a>`WPHX7934` | The `urlSlug` of a post type or taxonomy is not lowercase words and digits joined by hyphens, with at least one letter. | Set `urlSlug` to `"{slug}"`. |
| <a id="wphx7950"></a>`WPHX7950` | `Posts.create` or `Posts.update` names a field of a post that `Posts` cannot write yet, such as its password. | Remove `{field}`, or write it with a WordPress function that you declare as a Haxe extern. |
| <a id="wphx7951"></a>`WPHX7951` | A post type or taxonomy class's name has a character other than a letter, or two capitals in a row. | Rename `{class}`, such as to `{name}`. |
| <a id="wphx7952"></a>`WPHX7952` | The post type name that a post type class gives has more than 20 characters, which WordPress refuses. | Add `name: "{name}"` to the post type, a name of at most 20 characters that starts with a prefix of your own. |
| <a id="wphx7953"></a>`WPHX7953` | A post type's `name` is not a lowercase letter followed by at most 19 lowercase letters, digits and underscores. | Set `name` to `"{name}"`. |
| <a id="wphx7954"></a>`WPHX7954` | A post type or taxonomy name conflicts with a WordPress post type, taxonomy, query variable, REST route or REST save hook. | Set `name` to `"{name}"`. |
| <a id="wphx7955"></a>`WPHX7955` | A post type class is listed twice in `postTypes`. | Remove the second `PostTypes.of({class})`. |
| <a id="wphx7956"></a>`WPHX7956` | Two post types have one name. | Give `{class}` another name, such as `name: "{name}"`. |
| <a id="wphx7957"></a>`WPHX7957` | The URL slug of a post type or taxonomy, its `urlSlug` or else its class name in kebab case, is one that WordPress itself or another post type or taxonomy of the plugin uses. | Give `{class}` another URL slug, such as `urlSlug: "{slug}"`. |
| <a id="wphx7958"></a>`WPHX7958` | A post type's `supports` is not an array literal of `PostTypeSupport` constants. | Write `supports` as an array literal, such as `{example}`. |
| <a id="wphx7959"></a>`WPHX7959` | A post type's `supports` lists a feature twice. | Remove the second `{feature}`. |
| <a id="wphx7960"></a>`WPHX7960` | A post type's or taxonomy's `hierarchical`, `hasArchive` or `hiddenFromVisitors` is not the literal `true` or `false`. | Write `{option}: true` or `{option}: false`. |
| <a id="wphx7961"></a>`WPHX7961` | A post type's `menuIcon` is not the name of a Dashicons icon without `dashicons-`: lowercase words and digits joined by hyphens. | Set `menuIcon` to `"{icon}"`. |
| <a id="wphx7962"></a>`WPHX7962` | A post meta field has metadata other than `@:label` and `@:key`. | Rename `{metadata}` to {choice}, or remove it. |
| <a id="wphx7963"></a>`WPHX7963` | A post meta key is not an optional `_` and a lowercase letter followed by lowercase letters, digits and `_`, at most 255 characters in all. | Name the key of `{field}` with `@:key("{key}")`. |
| <a id="wphx7964"></a>`WPHX7964` | A post meta field stores a meta key that WordPress itself uses. | Store `{field}` under another key, such as with `@:key("{key}")`. |
| <a id="wphx7965"></a>`WPHX7965` | Two fields of a post type class store one meta key. | Store `{field}` under another key, such as with `@:key("{key}")`. |
| <a id="wphx7966"></a>`WPHX7966` | A post type's `auth` is not an object literal that maps post meta fields to capabilities. | Write `auth` as an object literal, such as `{example}`. |
| <a id="wphx7967"></a>`WPHX7967` | A post type's `auth`, or a meta panel's `controls`, names a field that the post type class does not have. | Rename `{field}` to {choice}, or remove it. |
| <a id="wphx7968"></a>`WPHX7968` | A capability in `auth` is not a `Capability` constant or a `Capability.custom` call written in place. | Write the capability in `auth`, such as `{example}`. |
| <a id="wphx7969"></a>`WPHX7969` | A capability in `auth` is one that every user has, that no user has, or that WordPress checks for one post, user or other item. | Give `{field}` a capability that some users have and that WordPress checks without naming an item, such as `ManageOptions`, or remove it from `auth`. |
| <a id="wphx7970"></a>`WPHX7970` | A post type sets `sanitize` or `auth`, but its class has no fields. | Remove `{option}`. |
| <a id="wphx7971"></a>`WPHX7971` | Two fields of a post type class have names that differ only in letter case, which the generated PHP cannot tell apart. | Rename `{field}` or `{other}` so that the names differ by more than letter case. |
| <a id="wphx7972"></a>`WPHX7972` | A post type's `supports` names a feature that `PostTypeSupport` does not have. | Rename `{name}` to {choice}. |
| <a id="wphx7973"></a>`WPHX7973` | The taxonomy name that a taxonomy class gives has more than 32 characters, which WordPress refuses. | Add `name: "{name}"` to the taxonomy, a name of at most 32 characters that starts with a prefix of your own. |
| <a id="wphx7974"></a>`WPHX7974` | A taxonomy's `name` is not a lowercase letter followed by at most 31 lowercase letters, digits and underscores. | Set `name` to `"{name}"`. |
| <a id="wphx7975"></a>`WPHX7975` | A taxonomy class is listed twice in `taxonomies`. | Remove the second `Taxonomies.of({class})`. |
| <a id="wphx7976"></a>`WPHX7976` | A taxonomy has the name of another taxonomy or of a post type of the plugin. | Give `{class}` another name, such as `name: "{name}"`. |
| <a id="wphx7977"></a>`WPHX7977` | A taxonomy class has fields, which would be term meta, and term meta is not supported yet. | Remove the fields of `{class}`. |
| <a id="wphx7978"></a>`WPHX7978` | A taxonomy names no post type to attach to. | Add the post types, such as `postTypes: [{example}]`. |
| <a id="wphx7979"></a>`WPHX7979` | A taxonomy's `postTypes` is not an array literal. | Write `postTypes` as an array literal, such as `postTypes: [{example}]`. |
| <a id="wphx7980"></a>`WPHX7980` | A post type reference names a class that `postTypes` of `WordPress.plugin` does not declare. | Add `PostTypes.of({class})` to `postTypes`, or name {choice}. |
| <a id="wphx7981"></a>`WPHX7981` | A post type reference is not a post type class of the plugin, `Post` or `Page`, written directly, not through a constant, a string or a type conversion. | Replace it with {choice}. |
| <a id="wphx7982"></a>`WPHX7982` | A taxonomy's `postTypes` names one post type twice. | Remove the second `{postType}`. |
| <a id="wphx7983"></a>`WPHX7983` | A sidebar's post type reference, or the `PostTypes.of` call of its post type, names the class by another name than its own, which the separately compiled editor script cannot match. | Replace {name} with `{class}`. |
| <a id="wphx7984"></a>`WPHX7984` | A post query's `meta` names a field that the post type class does not have. | Rename `{field}` to {choice}, or remove it. |
| <a id="wphx7985"></a>`WPHX7985` | A post query's `meta` does not name exactly one post meta field. | Keep one field in `meta`, such as `{example}`. |
| <a id="wphx7986"></a>`WPHX7986` | A post query sets `meta`, but its post type has no post meta: `Post`, `Page`, or a post type class without fields. | Remove `meta`. |
| <a id="wphx7987"></a>`WPHX7987` | A post query's `term` or `meta` is not an object literal of the fields it takes. | Write `{option}` as an object literal, such as `{example}`. |
| <a id="wphx7988"></a>`WPHX7988` | A taxonomy reference names a class that `taxonomies` of `WordPress.plugin` does not declare. | Add `Taxonomies.of({class}, {postTypes: [{postType}]})` to `taxonomies`. |
| <a id="wphx7989"></a>`WPHX7989` | A taxonomy reference names a taxonomy that is not attached to the post type that is read. | Add `{postType}` to the `postTypes` of `Taxonomies.of({class})`. |
| <a id="wphx7990"></a>`WPHX7990` | A taxonomy reference is a string, a constant or a conversion, not a taxonomy class name. | Replace it with {choice}. |
| <a id="wphx7991"></a>`WPHX7991` | The post of `Terms.forPost` is not a post record that `Posts.find` or `Posts.list` returns. | Pass a post that `Posts.find` or `Posts.list` returned, a `PostOf<T>` or a `Post`. |
| <a id="wphx7992"></a>`WPHX7992` | A post query's `term` names a taxonomy but no `slug`. | Add `slug` to `term`, such as `{example}`. |
| <a id="wphx7993"></a>`WPHX7993` | A write, a content read or `Posts.editUrl` needs a post record from `Posts.find` or `Posts.list`. | Pass a `Post`, or a `PostOf` of one post type class, such as the post that `Posts.find(Task, id)` returned. |
| <a id="wphx7994"></a>`WPHX7994` | `Posts.create` or `Posts.update` names a field that the post does not have. | Rename `{field}` to {choice}, or remove it. |
| <a id="wphx7995"></a>`WPHX7995` | The fields of `Posts.create` or `Posts.update`, or their `terms` or `meta`, are not an object literal with at least one field. | Write the values as an object literal, such as `{example}`. |
| <a id="wphx7996"></a>`WPHX7996` | A write sets `meta` for a post type class without fields. | Add a field to `{class}`, such as `public final due = "";`, or remove `meta`. |
| <a id="wphx7997"></a>`WPHX7997` | The result of a write, such as `Posts.update`, is not used, so a refused write would pass unnoticed. | Switch on the result, with the cases {cases}. |
| <a id="wphx7998"></a>`WPHX7998` | A write sets the status `Future` without a `date`, so WordPress would publish the post at once. | Add the date, such as `date: PostDate.site("2027-01-05T09:00")`, or write another status. |
| <a id="wphx7999"></a>`WPHX7999` | A write names a post meta field beside the post's own fields. | Write it in `meta`, such as `{example}`. |
| <a id="wphx8001"></a>`WPHX8001` | A project declares both `WordPress.plugin` and `WordPress.theme`. | Remove `WordPress.plugin` or `WordPress.theme`, and build the other in its own project. |
| <a id="wphx8002"></a>`WPHX8002` | A project declares `WordPress.theme` twice. | Remove this `WordPress.theme` call. |
| <a id="wphx8003"></a>`WPHX8003` | A theme has no `Index` template, which WordPress needs as `index.php` in every theme. | Add `Templates.of(Index, {render})` to `templates`. |
| <a id="wphx8004"></a>`WPHX8004` | Two templates of a theme fill the same place of the template hierarchy. | Remove one of the two templates of `{slot}` from `templates`. |
| <a id="wphx8005"></a>`WPHX8005` | A template's slot is a variable or an expression, not a `TemplateSlot` constructor. | Write the constructor itself, such as `{example}`. |
| <a id="wphx8006"></a>`WPHX8006` | A template, header or footer function does not take the values its place gives. | Take {choice}. |
| <a id="wphx8007"></a>`WPHX8007` | A field of a template record is not a value that the template can read from WordPress. | Rename `{field}` to `{name}`, or remove it. |
| <a id="wphx8008"></a>`WPHX8008` | A field of a template record has another type than the value WordPress gives under its name. | Change the type of `{field}` to `{type}`. |
| <a id="wphx8009"></a>`WPHX8009` | A template record is not a typedef of required `final` fields. | Declare the record as a typedef of `final` fields, such as `{example}`. |
| <a id="wphx8010"></a>`WPHX8010` | The `stylesheet` of a theme is not a `.css` file in one of the project's asset roots. | Set `stylesheet` to the path of a `.css` file in an asset root, such as `{example}`. |
| <a id="wphx8011"></a>`WPHX8011` | `Templates.of` or `Templates.external` is called outside the `templates` of `WordPress.theme`. | Move this `{call}` call into the `templates` array of `WordPress.theme`. |
| <a id="wphx8012"></a>`WPHX8012` | A template, header or footer function is outside the markup package. | Move `{function}` into `{markup}`. |
| <a id="wphx8013"></a>`WPHX8013` | A template's slot is not one of the `TemplateSlot` constructors. | Use {use} instead of `{slot}`. |
| <a id="wphx8014"></a>`WPHX8014` | A field of a template record is a value that WordPress gives at another place of the theme, not at this one. | Move `{field}` to {place}, or remove it. |
| <a id="wphx8015"></a>`WPHX8015` | A template's slot is a misspelt `TemplateSlot` constructor. | Rename `{written}` to `{slot}`. |
| <a id="wphx8016"></a>`WPHX8016` | A template, header or footer function takes a value that its place does not give. | Remove `{parameter}`. |
| <a id="wphx8017"></a>`WPHX8017` | A list template's function takes the record of the request before the posts. | Put `{posts}` first: `{signature}`. |
| <a id="wphx8018"></a>`WPHX8018` | A theme declares a menu location that no header, footer or `NotFound` function reads. | Read it as `final {location}:TemplateTagHtml;` in the record of the header, the footer or `NotFound`, or remove it. |
| <a id="wphx8019"></a>`WPHX8019` | A template record reads a value that WordPress gives only with a theme support that `supports` does not list. | Add `{support}` to `supports`. |
| <a id="wphx8020"></a>`WPHX8020` | A menu location's name is not one that a record can read as a field. | Rename `{location}` to `{example}`. |
| <a id="wphx8021"></a>`WPHX8021` | A theme declares one menu location twice. | Remove the second `MenuLocations.of("{location}", ...)`. |
| <a id="wphx8022"></a>`WPHX8022` | `MenuLocations.of` is called outside the `menus` of `WordPress.theme`. | Move this `MenuLocations.of` call into the `menus` array of `WordPress.theme`. |
| <a id="wphx8023"></a>`WPHX8023` | An entry of a theme's `supports` is not a `ThemeSupport` constructor. | Replace `{written}` with one of {choice}. |
| <a id="wphx8024"></a>`WPHX8024` | A menu location's fallback is not a `MenuFallback` constructor. | Rename `{written}` to `PageList`, or leave `fallback` out. |
| <a id="wphx8025"></a>`WPHX8025` | A menu location's description is not one line of text that Appearance > Menus can show. | Change the description to `{example}`. |
| <a id="wphx8026"></a>`WPHX8026` | A site record reads a menu location that `menus` does not declare. | Declare it in `menus` as `MenuLocations.of("{location}", "{description}")`, or remove it. |
| <a id="wphx8027"></a>`WPHX8027` | A theme's `supports` lists one support twice. | Remove the second `{support}`. |
| <a id="wphx8028"></a>`WPHX8028` | The path of an external template is not a `.php` file in one of the project's asset roots. | Set the path to a `.php` file in an asset root (`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists them), such as `{example}`. |
| <a id="wphx8029"></a>`WPHX8029` | The path of an external template names no file of the project. | Create `{path}`, or correct the path. |
| <a id="wphx8030"></a>`WPHX8030` | The path of an external template is outside the project. | Copy the file into an asset root, such as `{example}`. |

Retired codes: none.
<!-- END plugin-error-codes -->

## Hooks

A plugin lists its WordPress actions and filters in
`WordPress.plugin({hooks: [...]})`. Each entry is one `Hook.action` or
`Hook.filter` call: a hook reference, a named public static method, and an
optional priority.

```haxe
WordPress.plugin({
    hooks: [
        Hook.action(Hooks.init, Site.countInit),
        Hook.filter(Hooks.theTitle, Site.decorateTitle, Priority.of(5))
    ]
});
```

The hook reference carries the hook's contract: the arguments that the code
firing the hook passes and, for a filter, the type of the filtered value. A
callback takes the first arguments of the contract, as many as it needs, with
the same types, and a filter callback returns the filtered value's type. A
callback that does not fit is a compile error at the callback. The generated
plugin registers each method with `add_action` or `add_filter`, with
`accepted_args` set to the number of hook arguments the callback takes. The
save actions of a post type, `PostTypes.afterSave`, `PostTypes.saved` and
`PostTypes.restSaved`, are the exception: WordPress passes an object between
the post ID and the flag, so a callback with the flag gets `accepted_args` 3,
and a callback of `afterSave` gets at least 2, because its adapter checks the
post's type (see
[Post type references and saved posts](#post-type-references-and-saved-posts)).

**Order.** WordPress runs the callbacks of a hook from the lowest priority to
the highest, and the callbacks of one priority in the order in which they were
added. The plugin plan keeps the `hooks` entries in the order of the list, and
the generated plugin calls `add_action` and `add_filter` in that order. So the
plugin's callbacks at one priority run in the order that the list gives them.
Nothing sorts or merges the entries; one callback listed twice on one hook at
one priority is a compile error ([`WPHX7102`](#wphx7102)). Between two
plugins, the order in which WordPress loads them decides.
`scripts/scaffold/test-plugin-production.py` checks this in WordPress 7.0 with
two callbacks on one filter at one priority: they run in the order of the
list, and in the other order after the two entries are swapped in the source
and the plugin is built again.

The generated PHP calls every method that `WordPress.plugin` names by its
name: hook callbacks, route handlers, render functions, loaders, intros,
sanitize methods and lifecycle callbacks. Each must therefore be a normal
static method; an `inline`, `dynamic` or `macro` one is a compile error at the
place that names it ([`WPHX7028`](#wphx7028)), such as:

```text
WPHX7028: `Hook.filter` callback `fixture.markup.InlineViews.title` is `inline`, so the generated PHP cannot call it by its name. Fix: Remove `inline` from the declaration of `fixture.markup.InlineViews.title`.
```

The reflaxe.php compile of the markup package checks its functions again and
reports the same rule at the function.

`wordpresshx.WordPress.Hooks` holds the reviewed contracts: `init`,
`the_title`, `rest_api_init`, `admin_menu` and `admin_init`. Each one was
checked by hand against every WordPress 7.0 caller. `wordpresshx.CoreHooks`
has contracts for 1,489 more WordPress 7.0 core hooks, generated from their
docblocks.

**`Int` arguments that arrive as strings.** WordPress core passes many
documented `int` hook arguments as strings: IDs that `$wpdb` reads, option
values, and `$_POST` fields. So the generated adapter accepts an `Int` hook
argument when it is a PHP int, or a string that is the canonical decimal form
of an int, which `(string) (int) $value === $value` checks. `'5'`, `'0'` and
`'-7'` pass; `'007'`, `'-0'`, `'+5'`, `' 5'`, `"5\n"`, `'5.0'`, `'1e3'`,
`''` and `'0x1A'` do not. The value must also be within Haxe's 32-bit `Int`
range, -2147483648 to 2147483647. Your callback gets the int:

```php
// onSave(postId:Int, update:Bool)
if ( ( \is_int( $postId ) || ( \is_string( $postId ) && (string) (int) $postId === $postId ) ) && (int) $postId >= -2147483648 && (int) $postId <= 2147483647 && \is_bool( $update ) ) {
	\Acme\Probe\Runtime\Site::onSave( (int) $postId, $update );
```

An `Int` filter whose value arrives as `'5'` therefore returns the int `5`,
its documented type, when your callback runs, and later callbacks on that
filter get the int. When the adapter skips your callback, the value comes
back unchanged, as the string. `Bool` and `String`
arguments are never converted: `'1'` is not a `Bool`, and `5` is not a
`String`. REST route values and block attributes keep their exact checks.
`packages/cli/scripts/test-project-api.py` runs the generated adapter on 26
edge values, on the host's PHP and on PHP 7.4 and 8.4, and checks that the
core hook type recorder's rule (`scripts/wordpress-hooks/type-matches.php`)
accepts the same ones.

### Posts that a hook passes: `HookPost`

Many hooks pass a post, in PHP a `WP_Post`. A callback takes it as a
`HookPost`:

```haxe
import wordpresshx.api.HookPost;

// do_action( 'transition_post_status', $new_status, $old_status, $post )
Hook.action(CoreHooks.transitionPostStatus, Mail.onStatus)

public static function onStatus(newStatus:String, oldStatus:String, post:HookPost):Void {
    final task = post.as(Task); // Null<PostOf<Task>>
    if (task != null && newStatus == "publish" && oldStatus != "publish") {
        Mail.tell('${task.title} is published.');
    }
}
```

| | |
| --- | --- |
| `id`, `title`, `slug`, `date`, `modified`, `authorId`, `parentId`, `menuOrder` | As in a post that `Posts.find` returns, with the same types. |
| `content`, `excerpt` | The stored text, a `String`, as `Posts.storedContent` gives it. |
| `typeName`, `statusName` | The names, also of another plugin's post type (`"product"`) and of a status such as `"trash"`. |
| `status` | The status as a `PostStatus`; null for one that `PostStatus` does not have, such as the trash. |
| `post.hasType(Task)` | Whether it is a post of this type: a class of `postTypes`, `Post` or `Page`. |
| `post.as(Task)` | The post as a `PostOf<Task>`, with its `meta`, or as a `Post` for `Post` and `Page`. Null for a post of another type, or one whose `status` is null. |

**The values are the ones that WordPress passed.** Nothing is read from the
database again. So `CoreHooks.postUpdated`, whose contract is
`(postId:Int, postAfter:HookPost, postBefore:HookPost)`, gives you the title
before and after an update.

On the classic edit screen, WordPress passes a post whose texts it has escaped
for the form: `AT&T` is `AT&amp;T` there. That happens in `edit_form_top`,
`submitpost_box`, `enter_title_here` and other hooks of that screen. The
title, slug, content and excerpt of the `HookPost` are then read from the
stored post, so they are raw as everywhere else.

**`as` reads the meta when you call it.** A `WP_Post` holds no meta. While
`save_post` and `transition_post_status` run, WordPress has often not stored
the new meta yet: in a save of the block editor it never has. You then get the
old values. For code that needs the meta or the terms of a save, use
[`PostTypes.afterSave(Task)`](#post-type-references-and-saved-posts).

**A filter of an address can use `as`.** It reads the post's `link` too, and
WordPress runs filters such as `post_type_link` and `get_post_status` to make
that address. For the post whose address is being made, `link` is then `""` in
the callback, with `as` and with `Posts.find`. The filter's first argument has
the address so far. In a callback on `get_post_status`, use only `as`: for an
unpublished post, `Posts.find` asks whether the user may read it, WordPress
asks for the status to answer, and that has no end.

```haxe
Hook.filter(CoreHooks.postTypeLink, Tasks.address)

public static function address(url:String, post:HookPost):String {
    final task = post.as(Task);
    return task == null || task.meta.done ? url : url + "#open";
}
```

**Any post can come, from anybody.** `save_post` runs for the posts of every
plugin, for drafts, revisions and the trash. The texts can be a contributor's
that nobody has reviewed. They are ordinary `String` values, never HTML that
markup prints as it is: markup escapes them, also those of `post.as(Task)`, and
a `<script>` in a title arrives in the browser as text. A filter that returns a
`String` is not markup, so escape what you add there, or return `ServerMarkup`.
`HookPost` does not ask whether the current user may read the post. Before you
show one to somebody, read it with `Posts.find(Task, post.id)`, which does.

The generated adapter calls the callback only with a real `WP_Post` whose ID is
from 1 to 2147483647. For anything else, such as another object, an ID in its
place or null, it skips the callback and reports the call, as for an argument
of another type.

Limits: a `HookPost` is a copy, so a change to it does not reach WordPress. A
filter cannot return one, and a hook that the plugin fires cannot pass one
([`WPHX7127`](#wphx7127)): pass the ID. A callback in the markup package cannot
take one ([`WPHX7128`](#wphx7128)). There is no type yet for users, terms,
comments, or objects of other plugins such as `WC_Product`.

`packages/cli/scripts/test-wordpress-api.py` checks the values, `as` and
`hasType` against hand-made posts on PHP 7.4 and 8.4, and
`scripts/wordpress-hooks/test-wordpress.py` checks in WordPress 7.0 a
callback on `transition_post_status`, one on a hook of another plugin, an
object that is no `WP_Post`, a post with escaped texts, a filter of
`post_type_link` that reads its own post, and that a `<script>` in a post's title and
content reaches an admin page of the plugin only as escaped text.

### WordPress core hooks: `CoreHooks`

`wordpresshx.CoreHooks` has a typed contract for 1,494 WordPress 7.0 core
hooks: 1,489 generated from the docblocks in the WordPress 7.0 source, and the
five reviewed ones, whose `CoreHooks` fields stand for the `Hooks` fields. A
field is named after its hook in camel case:

```haxe
import wordpresshx.CoreHooks;
import wordpresshx.WordPress;

WordPress.plugin({
    hooks: [
        // apply_filters( 'the_content', $content )
        Hook.filter(CoreHooks.theContent, Pages.addFooter),
        // do_action( 'save_post', $post_id, $post, $update ): (postId:Int, post:HookPost, update:Bool) -> Void,
        // of which the callback takes the first ones that it needs
        Hook.action(CoreHooks.savePost, Pages.rememberSave),
        // apply_filters( 'excerpt_length', $number )
        Hook.filter(CoreHooks.excerptLength, Pages.shorterExcerpt),
        // The reviewed the_title: the same contract as Hooks.theTitle
        Hook.filter(CoreHooks.theTitle, Pages.markTitle)
    ]
});
```

Each field's documentation, which an editor shows during completion, gives
the docblock's summary, the call with its documented types and source line,
and the arguments that the contract leaves out and why.

`CoreHooks` is an abstract that holds only these static fields, not a class.
Haxe 4.3.7 copies the whole class that owns a field, with every field and
its documentation, into each completion item that it details. While
`CoreHooks` was a class, that was about 1.9 MB per item: completion after
`CoreHooks.` did not answer a client that asks for whole items, such as
`haxe --display` with a JSON-RPC request, and each item whose documentation
the VS Code extension showed cost 1.9 MB.

**What the contracts are worth.** Contracts are core's docblocks, narrowed
where core was seen or read to pass another type. An `Int` argument also
accepts the canonical decimal string of an int, as core passes database IDs
(see [Hooks](#hooks)). A runtime recorder checked part of the 1,202 contracts
that have typed arguments, on one single-site install; the rest are
unverified. If core passes another type, your callback is skipped with a
`_doing_it_wrong()` report; declare the hook yourself to replace the
contract.

`scripts/wordpress-hooks/extract-core-hooks.php` makes the contracts:

- A contract lists the documented arguments in order, up to the first one
  whose documented type is not exactly `string`, `int`, `bool` or `WP_Post`.
  Another object, an array, a union such as `string|false`, or a nullable type
  such as `WP_Post|null` stops it. A `WP_Post` is a
  [`HookPost`](#posts-that-a-hook-passes-hookpost): 70 contracts have one.
- A contract lists only the arguments that every core caller passes:
  `edit_terms` documents three arguments, but one caller passes two.
- An action whose first argument has no Haxe type gets a contract without
  arguments: `CoreHooks.preGetPosts` is `() -> Void`, because
  `pre_get_posts` passes only the `WP_Query`. A later version can add
  arguments at the end of a contract. A callback takes the first arguments of
  its contract, so it still compiles then.
- A filter whose filtered value cannot be typed has no contract, as
  `body_class` (`string[]`) and `upload_mimes` (`array`) have none.
- Hooks with a dynamic name, such as `save_post_{$post->post_type}`, names
  with `-` or `.`, hooks without a docblock, deprecated hooks and
  `@access private` hooks have no contract. Nor do `doing_it_wrong_run` and
  `doing_it_wrong_trigger_error`, which the adapter's own report fires.
- `scripts/wordpress-hooks/overrides.json` shortens or removes the contract
  of a hook whose docblock disagrees with what core passes, with the call
  site as evidence. It can only take arguments away, never change a type.
  `default_title` documents a `WP_Post`, but the Quick Edit row passes one with
  the ID 0, so `CoreHooks.defaultTitle` stops after the title.
  `notify_post_author` documents `bool`, but core passes
  `get_option( 'comments_notify' )`, the string `'1'`, so it has no
  contract; `month_link` documents `int $month`, but `redirect_canonical()`
  passes a piece of `?m=` such as `'05'`, which is not an `Int`, so
  `CoreHooks.monthLink` stops after the year (`day_link` too). The year
  stays: only a crafted request such as `?m=0999` passes a year with a
  leading zero, and then the adapter skips the callback and writes a
  `_doing_it_wrong()` report to the debug log, nothing else. Database IDs that arrive as
  numeric strings need no entry, because an `Int` accepts them. Five
  multisite entries still leave out such a value, because the recorder does
  not run multisite. The list has 37 entries.

| WordPress 7.0 hooks with a literal name | Count |
| --- | ---: |
| Contract with every documented argument | 958 |
| Contract that stops early, with at least one argument | 384 |
| Action contract without arguments (the first argument has another type) | 147 |
| Reviewed hook, through its alias of `Hooks` | 5 |
| Filter without a contract: its value is an array, object or callable (cannot be declared) | 646 |
| Filter without a contract: its value is a union, nullable, `mixed` or `float` | 158 |
| Filter whose contract the override list removes | 14 |
| Other hooks without a contract (deprecated, private, undocumented, fired by the adapter's report) | 87 |
| Name outside lowercase letters, digits and `_` | 44 |

WordPress 7.0 also has 326 hook calls with a dynamic name, which have no contract.

**At run time.** The compiler checks your callback against the contract;
it cannot check the contract against every caller, and themes and plugins
fire core hooks too. So the generated adapter checks each argument when the
hook runs, as for every hook. When a call passes another PHP type than the
contract says (a decimal string for an `Int` counts as an int), the adapter
skips your callback, returns a filter's value
unchanged, and reports the call with `_doing_it_wrong()` (see
[Declared hooks](#declared-hooks)). Your callback never receives a value of
the wrong type, but it misses that call. WordPress shows the report when
`WP_DEBUG` is on. A wrong contract on a hook that runs often reports on every
call, so with `WP_DEBUG_LOG` it can flood the debug log; declare the hook
with the right contract to fix it.

That report runs WordPress code that fires hooks of its own: with `WP_DEBUG`
on, `_doing_it_wrong()` translates its message (`gettext`) and calls
`wp_trigger_error()` (`wp_trigger_error_run`, `pre_kses`). A plugin may still
register callbacks on those hooks. While one of its adapters reports, a
mismatched call to another of its adapters returns without a second report,
so the report cannot repeat without end, and calls with the right types still
reach the callbacks.

**Declaring a core hook yourself.** A plugin may replace a generated
contract with its own declaration, as for any hook. The declaration then
stands for every call of the hook, so its types must hold for all of them.
The plugin of the core hook lane declares `add_term_relationship` itself,
with the two arguments it uses:

```haxe
public static final relationship:ActionHook<(objectId:Int, ttId:Int) -> Void> = Hook.declareAction("add_term_relationship");
```

This compiles with a warning ([`WPHX7119`](#wphx7119)) that names the
contract it replaces:

```text
Warning : WPHX7119: `CoreHooks.addTermRelationship` gives `add_term_relationship` the contract `(objectId:Int, ttId:Int, taxonomy:String) -> Void`, which this declaration replaces in the plugin. Fix: Use `CoreHooks.addTermRelationship` in place of this declaration if its contract fits the plugin.
```

A `String` term taxonomy ID would be wrong here: core passes the ID that
`term_exists()` returns, a string, for an existing term, but the int that
`wp_insert_term()` returns for a term it creates while saving the post.

A filter whose contract the override list removes may be declared too, with
the override's reason in the warning ([`WPHX7120`](#wphx7120)): `dashboard_secondary_items` really
passes the integer 3, so `(items:Int) -> Int` compiles. Three declarations
fail instead:

- One of the five reviewed hooks: register its `Hooks` field
  ([`WPHX7109`](#wphx7109)).
- A core hook as the other kind ([`WPHX7101`](#wphx7101)):
  `Hook.declareFilter("save_post")` fails, because `save_post` is an action,
  and `Hook.declareAction` of a filter fails, because an action adapter would
  make `apply_filters` return null.
- A filter whose documented value is never a `String`, `Int` or `Bool`: an
  array, an object or a callable ([`WPHX7108`](#wphx7108)).
  `Hook.declareFilter("body_class")` fails, because its value is a
  `string[]`.

The plugin plan records each registered generated contract in
`hookContracts`, as it does a declared one, and `wphx` checks it again with
the same rules before it emits PHP. `CoreHooks` exists only while the plugin
compiles: the private runtime's dead-code elimination drops it, so the
published plugin carries none of it.

Regenerate the file after a change to the generator or the override list, or
for another WordPress release:

```bash
bash scripts/wordpress-hooks/generate.sh          # write CoreHooks.hx
bash scripts/wordpress-hooks/generate.sh --check  # fail when the committed file differs
```

`generate.sh` first checks, with `scripts/wordpress/verify-distribution.py`,
that the pinned WordPress 7.0 image holds the official release tree locked in
`profiles/wp70-release/source.lock.json`. It then reads that tree with the
image's own PHP, without network, and formats the result with Haxe Formatter
1.18.0.

Checks: `packages/cli/scripts/test-project-api.py` registers every
`CoreHooks` field with the same checks as a declared contract, compares
hand-picked contracts with rows written by hand from the docblocks, checks
the compile errors above, and compiles two re-declared core hooks with their
warnings. `scripts/wordpress-hooks/test.sh <wphx.js>`, its own step of the CI
job `haxe (examples)` with a six-minute limit, does three things:

- It checks the generator's rules on a small hand-written source tree and
  runs `generate.sh --check`.
- It runs the type recorder (`scripts/wordpress-hooks/type-recorder.php`) in
  a fresh WordPress 7.0 site. The recorder notes the PHP type of every
  argument that WordPress passes to each contract's hook, at the earliest
  priority, at 10 and at 100. `type-driver.php` drives:
  - posts, revisions and meta (with `update_metadata_by_mid()`);
  - terms, comments, users and options;
  - an attachment and the Media Library's Attach action with `$_REQUEST`
    strings, a menu and links;
  - cron, REST, a sign-on, and admin Ajax handlers, among them Add to Menu;
  - archives, the calendar and an author box.

  A visitor then reads front-end pages and feeds over HTTP, and an
  administrator logs in and opens 31 admin screens. The recorder accepts an
  argument as the adapter does, so a canonical decimal string is an `Int`.
  The check fails when a contract receives a missing argument or another
  type, or when a hook it must see was never called: eleven hand-picked ones,
  such as `save_post`, `wp_head` and `month_link`, and the 21 hooks whose
  override entries it made unnecessary. Multisite paths are not driven.
- It installs a plugin on `theContent`, `savePost`, `excerptLength`,
  `commentsOpen`, `theTitle`, `gettext`, `wpTriggerErrorRun` and
  `addedTermRelationship`, and on its own declaration of
  `add_term_relationship` with `ttId:Int`. There, `wp_insert_post()`,
  `the_content()`, `wp_trim_excerpt()`, `comments_open()` and
  `get_the_title()` call the Haxe callbacks with the documented types: both
  term hooks get the term taxonomy ID, which core passes as the string
  `'1'`, as the `Int` 1. Its callback on `transitionPostStatus` gets a task
  as `wp_insert_post()`, `wp_publish_post()` and `wp_trash_post()` pass it, and
  one on `form-plugin/entry.saved`, a hook of another plugin, a post. The only
  `_doing_it_wrong()` report is for an object that is no `WP_Post`. With `WP_DEBUG` on, another
  plugin's `gettext` filter returns null and another plugin fires
  `wp_trigger_error_run` with a number; each mismatch is reported once, and
  the request ends.

### Declared hooks

Any other hook needs a declared contract: a hook of another plugin, such as
WooCommerce, a WordPress hook that `CoreHooks` has no contract for, or a hook
of the plugin itself. Declare it with `Hook.declareAction` or
`Hook.declareFilter`. The type of the static field is the contract:

```haxe
import wordpresshx.WordPress;

final class Shop {
    // WooCommerce: do_action( 'woocommerce_payment_complete', $order_id, $transaction_id )
    public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");

    // WooCommerce: apply_filters( 'woocommerce_get_price_html', $price_html, $product )
    public static final priceHtml:FilterHook<(html:String) -> String> = Hook.declareFilter("woocommerce_get_price_html");

    public static function onPaid(orderId:Int):Void {}

    public static function decorate(html:String):String {
        return html + " (incl. tax)";
    }
}
```

```haxe
WordPress.plugin({
    hooks: [
        Hook.action(Shop.orderPaid, Shop.onPaid),
        Hook.filter(Shop.priceHtml, Shop.decorate)
    ]
});
```

A callback on a declared hook gets the same checks as one on a reviewed hook,
against the arguments that the declaration lists. It may take only the first
of them, and a callback of the markup package may return `ServerMarkup` for a
`String` filter. A declaration that breaks one of these rules does not
compile:

- The hook name is a literal string of lowercase letters, digits and
  underscores. A single `/`, `-` or `.` may stand between two of them, as in
  `acf/save_post` and `form-plugin/entry.saved`. Capital letters, `=` and
  quotes are refused, and so are names that WordPress fires itself with one of
  the three signs, such as `load-post.php` or `load-edit.php`
  ([`WPHX7108`](#wphx7108)).
- The hook has no reviewed contract. Declaring `the_title` fails and names
  `Hooks.theTitle`.
- A WordPress 7.0 core hook is declared as its own kind, and never a filter
  whose value is an array, an object or a callable, such as `body_class`.
  Declaring a hook that `CoreHooks` covers compiles with a warning that
  names the contract it replaces (see
  [Declaring a core hook yourself](#wordpress-core-hooks-corehooks)).
- The hook is not `all`, `doing_it_wrong_run` or
  `doing_it_wrong_trigger_error`. The adapter reports a mismatched call with
  `_doing_it_wrong()`, which fires those hooks, so a callback on one of them
  would report into itself until PHP runs out of memory.
- Each argument has a name and is a required `String`, `Int`, `Bool` or
  [`HookPost`](#posts-that-a-hook-passes-hookpost). Code
  can pass more arguments than a contract lists, so a contract may stop
  before an argument of another type, as `priceHtml` stops before
  WooCommerce's product object.
- A filter's first argument is the filtered value, a `String`, `Int` or
  `Bool`, and the filter returns its type. An action returns `Void`.
- One field declares each hook. A second field that declares the same hook
  name fails where it is registered or [fired](#firing-the-plugins-own-hooks).
  A declaration that the plugin does neither with is not checked against
  others.
- The field has the contract as its type. `Hook.declareFilter` without a
  `FilterHook<...>` field type fails.

The contract is the author's statement about the code that fires the hook,
which the compiler cannot see. So the generated adapter checks each argument
when WordPress calls it, as it does for a reviewed hook: when an argument is
missing, has another PHP type, or is an integer outside the 32-bit Haxe `Int`
range, the filter returns its value unchanged or the action does nothing, and
`_doing_it_wrong()` reports the call. An `Int` argument may be the canonical
decimal string of an int, such as `'42'`, which the callback gets as the int
(see [Hooks](#hooks)); `'042'` is a mismatch. WordPress shows that report only when
`WP_DEBUG` is on. `_doing_it_wrong()` fires hooks of its own, and other
plugins listen to them; when one of those calls an adapter of the plugin with
mismatched arguments again, the nested call returns its value without a second
report.

The plugin plan records the contract of each registered declared hook once,
in `hookContracts`, in the order of their first registration. `wphx` checks
the contracts again before it emits PHP: a rewritten contract that replaces a
reviewed hook, names a hook that `_doing_it_wrong()` fires, leaves the
alphabet, takes another argument type, drops a filter's value, no longer fits
its callback, has no registration, or is out of order is refused. A rewrite
that turns a filter into an action is refused by the private compile, which
compares each callback's planned result type with the method.

The contracts of `PostTypes.saved` and `PostTypes.restSaved` record all three
arguments that WordPress passes, with the type `Skipped` for the one that no
callback takes and `PostId` for the `WP_Post` whose ID a callback takes:
`postId:Int, post:Skipped, update:Bool` on `save_post_<type>` and
`post:PostId, request:Skipped, creating:Bool` on `rest_after_insert_<type>`.
`wphx` accepts a contract with `Skipped` or `PostId` only in exactly one of
these two shapes, on a post type of the plugin, `post` or `page`, and refuses
a callback registered on two hooks that pass its parameters from different
places, since one adapter serves each callback. `PostTypes.afterSave` names
`wp_after_insert_post`, which WordPress fires for every post type, so it has
no contract in `hookContracts`: its registration records the post type
(`"postType": "task_board_task"`, null on every other registration), and its
arguments are fixed, `postId:Int, post:PostOfType, update:Bool,
postBefore:Skipped`, where the adapter compares the `WP_Post`'s type with the
registration's. `wphx` accepts a post type only on `wp_after_insert_post`,
for a post type of the plugin, `post` or `page`, and refuses a callback
registered for two post types or on another hook as well.

Limits:

- A filter of another plugin declared with `Hook.declareAction` compiles.
  WordPress runs actions and filters alike, and an action adapter returns
  nothing, so every `apply_filters` on that hook returns null. Declare filters
  with `Hook.declareFilter`. WordPress 7.0 core hooks are refused as the
  wrong kind.
- A published contract is verified only as far as its callbacks take
  arguments. The adapter receives and checks only those, and the reader
  compares only those with the callbacks. The arguments after them appear in
  `hookContracts` as declared, and a rewritten plan can change them unnoticed.
- The only object that an argument can be is a `WP_Post`. End the contract
  before another one, such as a `WC_Product`.
- Write a dynamic hook name, such as `save_post_product`, in full. For one
  with `/`, `-` or `.`, WordPress's own name patterns are refused, and some
  are wide: WordPress fires `load-*`, so another plugin's `load-reports.now`
  cannot be declared.
- A hook name with a `=`, such as `acf/load_value/name=price`, or a capital
  letter cannot be declared yet ([`WPHX7129`](#wphx7129)).
- A plugin fires only hooks whose names start with its slug (see
  [Firing the plugin's own hooks](#firing-the-plugins-own-hooks)).

`packages/cli/scripts/test-project-api.py` checks the recorded plan, each
compile error above, and the adapter's guard against a nested report.
`scripts/scaffold/test-plugin-rest.py` declares a custom filter and a custom
action in its plugin, checks their generated PHP, and refuses rewritten
contracts and a filter rewritten into an action. In WordPress 7.0 it fires
both hooks with `apply_filters` and `do_action`, the way another plugin
would: with matching arguments, with a decimal text ID (`'7'`, which the
callbacks get as the `Int` 7), with a text ID with a leading zero, without
the ID, with an integer outside the `Int` range, and from a
`doing_it_wrong_run` listener while the adapter reports.

### Firing the plugin's own hooks

The declaration that a callback is registered on also fires the hook, so that
other plugins can extend yours. An action has `fire`, and a filter has `apply`:

```haxe
final class Shop {
    public static final orderShipped:ActionHook<(orderId:Int, express:Bool) -> Void> = Hook.declareAction("my_shop_order_shipped");
    public static final badge:FilterHook<(label:String, count:Int) -> String> = Hook.declareFilter("my_shop_badge");

    public static function ship(orderId:Int):Void {
        orderShipped.fire(orderId, true);
    }

    public static function newBadge(count:Int):String {
        return badge.apply("New", count);
    }
}
```

The generated PHP has the ordinary calls, with the name written out, so other
plugins and tools find an ordinary hook (`PhpHooks` checks the result):

```php
\do_action("my_shop_order_shipped", $orderId, true);

$wphxValue = "New";
return PhpHooks::text("my_shop_badge", $wphxValue, \apply_filters("my_shop_badge", $wphxValue, $count));
```

`fire` and `apply` work in all server code outside the markup package: hook
callbacks, route handlers, loaders, form actions and what they call. The hook
does not have to be in `hooks` of `WordPress.plugin`; list it there only for a
callback of your own. The rules:

- **Arguments.** All of the contract's arguments, each of its type; another
  number is [`WPHX7124`](#wphx7124), and a value of another type or one that
  can be null is Haxe's own error at the argument. Each is evaluated once, the
  filtered value first.
- **Only the plugin's own hooks.** The hook's name must start with the slug in
  snake case, `my_shop_` for `my-shop`, as WordPress's plugin handbook asks
  for. A hook of WordPress or of another plugin is
  [`WPHX7125`](#wphx7125): code that listens to `woocommerce_payment_complete`
  would take your call for a paid order. A hook of WordPress is each literal
  name in the WordPress 7.0 source, and each name that WordPress builds, such
  as `save_post_*` with a post type, when the pattern has a fixed end
  (`widget_*_instance`) or its fixed start covers your prefix. So the plugin
  `save-post` cannot fire `save_post_product`, but `user-role-editor` can fire
  `user_role_editor_saved`, although WordPress fires `user_*` for each user
  field. Patterns that start with the changing part, such as `*_template`, are
  not checked: they fit names of any plugin.
- **One declaration.** Two fields that declare the same name are
  [`WPHX7110`](#wphx7110) at the second one that the plugin uses, whether it
  is registered or fired, also when their contracts are equal. A field that
  nothing uses is not compared.
- **The declaring field.** Call `fire` or `apply` on the static field itself. A
  local variable that holds it is [`WPHX7104`](#wphx7104), since the name
  would not be known in the build.
- **Not in markup.** Markup only renders the values it is given
  ([`WPHX7706`](#wphx7706)). Fire the hook in the loader.
- **Not in the browser.** A class of the editor package cannot fire hooks
  ([`WPHX7126`](#wphx7126)). Editor code that calls a function of another class
  which fires one compiles, and the call throws `NotImplementedException` in
  the browser.

**The result of a filter** comes from code that Haxe has not seen, so it is
checked as the arguments of a callback are. A value of the declared type is
taken, and for an `Int` also its canonical decimal text, such as `'5'`. A `Bool`
is only `true` or `false`: `1`, `0` and `'1'` are refused. For any other value, such as the null of a callback that forgot to return, `apply`
gives the value that you passed, and `_doing_it_wrong()` reports the filter,
which WordPress shows only when `WP_DEBUG` is on. Nothing stops the
visitor's page. When nothing listens, the result is the value too. Only the end
of the chain is checked: a callback gets what the one before it returned, as
always in WordPress.

A `String` that comes back is text that anyone could have written. Markup
escapes it like any other text, and it is no `ServerMarkup` or
`RenderedContent`.

**An exception** of a callback is not caught: it reaches the code that called
`fire` or `apply`, as in PHP.

**While plugins load**, a hook reaches only the plugins that WordPress loaded
before yours, as in PHP. That concerns code that runs at once, such as the
initializer of a static field. Fire from a callback of `plugins_loaded` or a
later hook to reach all.

**In `wphx test`** no WordPress runs and nothing listens: `fire` does nothing,
and `apply` gives its first argument. So code that fires hooks can be tested.

`packages/cli/scripts/test-project-api.py` checks the compile errors.
`packages/cli/scripts/test-wordpress-api.py` compares the generated PHP with PHP
written by hand and checks results of every type, a report inside a report, and
exceptions. In WordPress 7.0, `scripts/scaffold/test-plugin-rest.py` lets a
plugin written by hand in PHP (`plugin-rest-listener.php`) listen to an action
and three filters that Haxe code fires.

Limits:

- A plugin whose existing hooks do not start with its slug, such as `edd_` for
  `easy-digital-downloads`, cannot fire them (`wordpresshx-khj.1.138`). Nor can a plugin run a filter of
  WordPress, such as `the_content`; `Posts.renderedContent` does that for a post.
- The arguments and names have the limits of every
  [declared contract](#declared-hooks): no objects and no arrays, and a name has lowercase letters, digits
  and `_`, with a single `/`, `-` or `.` only between two of them.

## REST routes

A plugin lists its REST routes in `WordPress.plugin({routes: [...]})`. Each
entry is one `Rest.get`, `Rest.post`, `Rest.put`, `Rest.patch` or
`Rest.delete` call: the path, who may call the route, and a named public
static method that serves it. A route can also be an action that AI agents and other
plugins find and call: see [abilities](#routes-that-agents-can-call-abilities).

```haxe
WordPress.plugin({
    routes: [
        Rest.get("/convert/{grams}", Public, Kitchen.convert),
        Rest.get("/kitchen", UserCan(EditPosts), Kitchen.status),
        Rest.get("/recipes/{id}", Public, Recipes.find),
        Rest.post("/recipes", UserCan(EditPosts), Recipes.add),
        Rest.patch("/recipes/{id}", UserCan(EditPosts), Recipes.change),
        Rest.delete("/recipes/{id}", UserCan(EditPosts), Recipes.remove),
        Rest.get("/recipes", Public, Recipes.list)
    ]
});

public static function convert(grams:Int):Conversion { ... }  // {grams, ounces}
public static function status():KitchenStatus { ... }        // {open}
public static function find(id:Int):Null<Recipe> { ... }     // in Recipes; null answers 404
public static function add(body:NewRecipe):Recipe { ... }    // the JSON body, decoded and checked
public static function change(id:Int, body:RecipeChanges):Recipe { ... }
public static function remove(id:Int, query:RemoveOptions):Recipe { ... }  // DELETE /recipes/7?force=true
public static function list(query:RecipeList):Array<Recipe> { ... }        // GET /recipes?page=2&per_page=20
```

The generated plugin registers each route with `register_rest_route()` on
`rest_api_init`, in this order, for its one method: `GET`
(`WP_REST_Server::READABLE`), `POST` (`WP_REST_Server::CREATABLE`), `PUT`
(`'PUT'`), `PATCH` (`'PATCH'`) or `DELETE` (`WP_REST_Server::DELETABLE`).
`PUT` and `PATCH` are written by name, because `WP_REST_Server::EDITABLE`
would also admit `POST`. WordPress keeps the routes of one path together
and calls the first one that serves the request's method, so `GET /recipes`
and `POST /recipes` are two routes, and a method that no route of the path
serves answers 404 (`rest_no_route`).

**Namespace.** Every route of the plugin is in one REST namespace, which
WordPress puts before the path: `/wp-json/recipe-cards/v1/convert/250`. It
is the plugin slug followed by `/v1`, as WordPress's REST handbook advises (a
namespace unique to the plugin, with a version). Set another one with
`restNamespace`, such as `WordPress.plugin({restNamespace: "recipes/v2",
routes: [...]})`: lowercase words joined by hyphens, a `/` and a version
`v<digits>`. The namespaces in which WordPress 7.0 registers its own routes
are refused, whether written or derived from the slug: `wp/...`,
`oembed/...`, `wp-site-health/...`, `wp-block-editor/...`,
`wp-abilities/...` and `batch/v1`. A route there would sit beside core's
routes, and WordPress calls the first route that matches. A plugin named
`wp` or `oembed` therefore needs `restNamespace`. Other `wp-` names, such as
the default `wp-mail-smtp/v1` of a plugin with that slug, are allowed;
a later WordPress release could still register one of them.

**Path.** Each `{name}` in the path is a path value. WordPress passes it to
the handler parameter of the same name, which is `Int` or `String`, and every
handler parameter before the settings must be in the path. The parameter's
type gives the pattern that WordPress matches and the argument schema it
checks before the permission and the handler run:

| Parameter | Pattern | Schema |
| --- | --- | --- |
| `Int` | `\d+` | `integer` from -2147483648 to 2147483647, the range of a Haxe `Int`; WordPress answers 400 outside it |
| `String` | `[^/]+`, one path segment | `string` |

For another pattern, write it after a colon: `"/greetings/{name:[a-z-]+}"`
or `"/items/{id:[^/]+}"`. It is a PCRE that WordPress matches without regard
to case. It must close every group and character class it opens, so that it
cannot end the value early, it may not name a group of its own, and it may
not use `\c`, which PCRE reads with the next character as one control
character (so `\c(` opens no group). The build compiles each route that has
a pattern of its own with PHP's `preg_match`, as WordPress matches it
(`'@^' . $route . '$@i'`), using the `php` on the PATH that the PHP quality
gate also runs. A pattern that PCRE refuses, such as `[z-a]` or `x{2,1}`, is
then a compile error at the route instead of a route that never matches. Text outside the braces is
literal: letters, digits, `/`, `-`, `_`, `.` (matched as a dot) and `~`. So
`"/convert/{grams}"` becomes the route `/convert/(?P<grams>\d+)`, which is what
the plugin plan and the generated PHP hold.

**Permission.** A route does not compile without one. `Public` generates
`'permission_callback' => '__return_true'`, which WordPress documents for
routes meant to be public. `UserCan(capability)` generates one adapter method
that returns `current_user_can()` for that capability; when it fails,
WordPress answers 401 to visitors and 403 to logged-in users. `Capability`
holds twelve primitive capabilities that need no object ID, each documented
with the roles that WordPress 7.0's `populate_roles()` gives it: `Read`,
`EditPosts`, `PublishPosts`, `UploadFiles`, `EditOthersPosts`, `EditPages`,
`ModerateComments`, `ManageCategories`, `ManageOptions`, `ListUsers`,
`EditThemeOptions` and `ActivatePlugins`. Settings pages use the same type
(`SettingsCapability` is now another name for it) and admit only
`ManageOptions`, which `options.php` checks. A capability that the site or
another plugin adds is `Capability.custom("manage_recipes")`, with a literal
name of lowercase letters, digits and underscores. Routes, notices, admin
pages, their actions and `auth` of post meta all take it.

Nobody has a custom capability until something grants it, administrators
included, so a page or route that asks for one is closed at first. The one
exception is a network's super admin on a multisite, whom WordPress gives
every capability except `do_not_allow`. So test it with an ordinary
administrator. WordPressHx cannot add a capability to a role yet. Another
plugin has to: the one whose capability it is, or a role editor; or run
`wp cap add administrator manage_recipes` once on the site. WordPress stores
the grant in the database, where it stays when the plugin is deleted.

wphx tells the WordPress Coding Standards, which otherwise know only
WordPress's own capabilities, the custom names that this plugin declares, for
this plugin's check only. Two kinds of name are compile errors where they are
written:

- a role such as `editor`, or a user level such as `level_10`
  ([`WPHX7241`](#wphx7241));
- a name with one letter more, less or other than a WordPress capability that
  needs no object, or with two neighbouring letters swapped, such as
  `manage_option` ([`WPHX7242`](#wphx7242)). It can be a typing mistake or a
  name of your own, such as `edit_hosts` beside `edit_posts`. A capability of
  your own then needs a more distinct name, such as one with the plugin's name
  in it. One of another plugin that is this close cannot be named.

Other mistakes pass as custom names: two wrong letters, a misspelt
WordPress name of one word (`read`, `export`, `import`, `customize`), and a
name near one that WordPress checks for one object, such as `edit_comments`
beside `edit_comment`. These fail closed: nobody has such a capability, so nobody
gets in, except a network's super admin.

**Query values.** The handler of a route of any method may take the values
of the query string as a parameter named `query`, after its path values and
before its `body` and its settings: a record of the values that the request
may send.

```haxe
enum abstract RecipeOrder(String) {
    final Date = "date";
    final Title = "title";
}

// GET /recipes?page=2&per_page=20&search=soup&orderby=title
typedef RecipeList = {
    @:default(1) final page:Int;                // reads 1 when the request leaves it out
    @:default(10) final per_page:Int;           // the key is the field's name exactly
    final ?search:String;                       // may be left out; reads as null
    @:default(Date) final orderby:RecipeOrder;  // an enum abstract: one of its constants
}

typedef RemoveOptions = {
    @:default(false) final force:Bool;  // DELETE /recipes/7?force=true; false without it
}

public static function remove(id:Int, query:RemoveOptions):Recipe {
    return query.force ? Recipes.delete(id) : Recipes.trash(id);
}
```

Written by hand, the same `GET /recipes` contract is an `args` array, and a
callback that reads `$request['per_page']` and trusts that it was converted:

```php
'args' => array(
    'page'     => array( 'type' => 'integer', 'default' => 1, 'validate_callback' => 'rest_validate_request_arg', 'sanitize_callback' => 'absint' ),
    'per_page' => array( 'type' => 'integer', 'default' => 10, 'validate_callback' => 'rest_validate_request_arg', 'sanitize_callback' => 'absint' ),
    'search'   => array( 'type' => 'string', 'sanitize_callback' => 'sanitize_text_field' ),
    'orderby'  => array( 'type' => 'string', 'enum' => array( 'date', 'title' ), 'default' => 'date' ),
),
```

WordPress checks the request the same way in both cases; the generated plugin
registers such an array. What the record adds is one source: nothing checks
that the hand-written callback reads the names and types that `args`
declares, that a default is one of the `enum`, or that a renamed key is
renamed everywhere, and the typed handler reads `query.per_page` as an `Int`,
so `query.per_pgae` is a compile error.

A field is a `String`, an `Int`, a `Bool`, or an enum abstract over `String`
or `Int`. A field without `?` must be sent; a field written `?name` or
`@:optional` may be left out and reads as null; a field with
`@:default(value)` may be left out and reads that value, which is one literal
of the field's type (a decimal `Int` such as `1` or `-1`, `"title"`, `true`)
or, for an enum abstract, the name of one of its constants (`Main`, or
`RecipeOrder.Date` with the abstract's name or path). The query key is the
field's name exactly, with no renaming: write `final per_page:Int` for
WordPress's usual `?per_page=20`.

The generated plugin registers each field as an `args` entry of the route,
next to the path values, so WordPress checks and converts the text of the
query string before the permission check and the handler run, and the REST
index (`GET /wp-json/recipe-cards/v1`) describes the route:

| Field | `args` entry | WordPress accepts |
| --- | --- | --- |
| `String` | `'type' => 'string'` | any text, `?text=` included (the empty string) |
| `Int` | `'type' => 'integer'`, `minimum` and `maximum` of a Haxe `Int` | a whole number within that range, as `rest_is_integer` decides: `5`, `+5`, `5.0` and `1e1` are integers, `5.5`, `five` and the empty `?page=` are not |
| `Bool` | `'type' => 'boolean'` | `true`, `false`, `1` or `0`, in any letter case (`rest_is_boolean`); not the empty `?force=` |
| enum abstract | `'type' => 'string'`, or `'integer'` with the bounds of an `Int`, and `'enum' => array( ... )` of its constants' values | one of them: a string exactly, an integer as `rest_is_integer` reads it, so `2.0` is `2` |
| required field | `'required' => true` | |
| field with `@:default(value)` | `'default' => value` | |

| Request | Answer |
| --- | --- |
| a required value left out | WordPress's `rest_missing_callback_param`, `Missing parameter(s): <name>`, with `params` |
| a value of another type, or an `Int` outside its range | WordPress's `rest_invalid_param`, `Invalid parameter(s): page`, with `params` and `details` (`rest_invalid_type`, `rest_out_of_bounds`) |
| a value outside an enum's constants | WordPress's `rest_invalid_param`, with the detail `rest_not_in_enum`: `orderby is not one of date and title.` |

WordPress answers these before the permission check, as it does for path
values, so a visitor learns that `?force=maybe` is not a boolean before it
learns that it may not delete. Several wrong values are named together:
`Invalid parameter(s): page, per_page`.

The generated adapter then reads each value from the query string only
(`get_query_params()`): WordPress's own required check would also accept a
value of the same name from a JSON or form body, which the handler never
reads, so the adapter answers `rest_missing_callback_param` itself for a
required value that the query string leaves out, with the same `params` as
WordPress's. A handler that takes no `body` answers 400 `rest_invalid_param`,
`Query value(s) sent in the request body: force. Send them in the query
string.`, for a JSON or form body
that holds a query value's name: WordPress checks that value against the
query value's schema, but the handler would not read it, so
`apiFetch({method: 'DELETE', data: {force: true}})` would otherwise trash
instead of delete. Send query values in the path, such as
`apiFetch({path: '/recipe-cards/v1/recipes/7?force=true', method: 'DELETE'})`.
(A handler that takes `body` refuses such a field as one its record does not
declare.) It applies each default,
checks each value's type again, as it does for path values, and answers 400
`rest_invalid_param` for a value that WordPress did not convert, such as one
that another plugin put there, or a `String` that is not valid UTF-8. Names
that the record does not declare, such as a client's cache buster, are not
read. The handler gets a record with exactly the declared fields, so it
reads `query.page` as an `Int` with no check of its own, and `query.pgae` is
a compile error. The private compile checks that the handler's `query` has
the fields, types and defaults that the plan records.

WordPress's REST API reads some query values itself, so a query field may
not have their names: `rest_route`, and every name that starts with `_`,
such as `_fields`, `_embed`, `_envelope`, `_method` and `_wpnonce`
([`WPHX7234`](#wphx7234)). WordPress core reads a few more on every request,
which the check does not refuse, such as `customize_changeset_uuid`,
`wp_customize`, `wp_theme_preview` and `wp_scrape_key`; avoid them too. A query field may not have the name of a path
value or of a body field either: WordPress keeps one `args` schema per name
and checks every value of that name against it, a JSON body's included.

**JSON body.** The handler of a `POST`, `PUT`, `PATCH` or `DELETE` route
may take the request's JSON body as a parameter named `body`, after its
path values and its query values and before its settings: a record of the
fields that the request sends.

```haxe
typedef NewRecipe = {
    final title:String;
    final ?note:String;            // may be left out or null; reads as null
    final tags:Array<String>;
    final course:Course;           // an enum abstract: one of its constants
    final author:{final name:String; final rank:Int;};
}

typedef RecipeChanges = {          // a PATCH sends only what it changes
    final ?title:String;
    final ?vegetarian:Bool;
}
```

A field holds what an answer holds: a `String`, an `Int`, a `Bool`, an enum
abstract over `String` or `Int`, a record, or an `Array` of these. A field
of the body record itself may be optional (`?name` or `@:optional`); a field
of a record inside it may not. The generated adapter decodes the body before
the handler runs, after WordPress has checked the permission, and answers
400 when it is not that record:

| Body | Answer |
| --- | --- |
| not a JSON object: no body, a form or text body, a JSON array, string, number, boolean or `null` | `rest_invalid_json`, `The request body is not a JSON object.` |
| JSON that does not parse | WordPress's own `rest_invalid_json`, `Invalid JSON body passed.`, before the permission check |
| a field that the record does not declare | `rest_invalid_param`, `Invalid parameter(s): colour, size` |
| a required field left out | `rest_missing_callback_param`, `Missing parameter(s): title, course` |
| a field of another type, at any depth: a number for a `String`, `"5"`, `1.0` or an int beyond 32 bits for an `Int`, a value outside an enum's constants, a JSON object (also `{}`) for an `Array`, a JSON array (also `[]`) for a record, a record with a field left out or added | `rest_invalid_param`, `Invalid parameter(s): <the body's field>` |

The body is the raw request body, decoded when the request has a JSON
content type (`WP_REST_Request::is_json_content_type()`), so a client sends
`Content-Type: application/json`, as `apiFetch` does. It is decoded as
WordPress decodes it, except that JSON objects stay objects
(`json_decode( $body, false )`): decoded to PHP arrays, `{}` and
`{"0":"a"}` would be the lists `[]` and `["a"]`, and a record could not be
told from an `Array`. The decoded record reaches the handler as the private
runtime's own values: a record as an anonymous structure, an `Array` as a
Haxe `Array`, with only its declared fields. The private compile checks that
the handler's `body` has the record that the plan records, so a project
macro that rewrites a planned body fails the build instead of handing the
handler values of other types.

WordPress itself reads a JSON body before the route runs. A route with path
values or query values registers them as `args`, and WordPress 7.0 checks
every top-level body field that has the name of one against its schema
(`WP_REST_Request::sanitize_params`), so a body field named like a path value
or a query value is a compile error ([`WPHX7226`](#wphx7226),
[`WPHX7233`](#wphx7233)). For such a route, a JSON body that is a string,
number or boolean makes that same core function loop over it and raise a PHP
warning before the route answers 400; with `WP_DEBUG_DISPLAY` on, the
warning text comes before the JSON. This is WordPress core's own behavior; a
route without path values and query values registers no `args`, so
WordPress skips the check.

**Nonce.** WordPress decides who sends a request before any route runs. A
logged-in browser's request authenticates with its cookies only together
with the REST nonce, which `apiFetch` sends in the `X-WP-Nonce` header (or
`_wpnonce` in the query string): `rest_cookie_check_errors` runs a request
without a nonce as a visitor's, so a `UserCan` route answers 401, and
answers 403 (`rest_cookie_invalid_nonce`) to a nonce that does not verify.
The generated permission check calls `current_user_can()` for the user that
WordPress decided, for every method, so a page on another site cannot make
a logged-in user's browser write through a route. This includes a `GET`
request that asks for another method with `_method=DELETE`, which
WordPress allows. Application passwords and other authentication need no
nonce. A `Public` route accepts writes from anyone, visitors included.

Editor and admin scripts call a route with `apiFetch`, which sends the nonce
and the JSON content type:

```js
apiFetch({path: '/my-plugin/v1/todos', method: 'POST', data: {title: 'x', tags: []}})
```

A script without `apiFetch` must send the nonce that
`wp_create_nonce('wp_rest')` gives in the `X-WP-Nonce` header. Code in
TypeScript can use [the typed client](#calling-the-routes-from-typescript)
instead.

**Answer.** The handler returns a record or an `Array`, and WordPress sends
it as a JSON object or array with status 200. Inside it, a value is a
`String`, an `Int`, a `Bool`, an enum abstract over `String` or `Int` (sent
as its underlying value, so `PostStatus.Publish` is `"publish"`, and always
one of its constants), a record, or an `Array` of any of these. So a handler can return `wordpresshx.api.Post`,
`Array<Post>`, or a record that holds them:

```haxe
public static function drafts():Array<Post> { ... }       // [{"id":7,"type":"post","status":"draft",...}, ...]
public static function latest():LatestPosts { ... }       // {"site":"...","posts":[...]}
public static function post(id:Int):Null<Post> { ... }    // the post, or 404
```

A record's fields are sent in the order they are declared, and only those
fields. When they come from several files, as in
`typedef Scored = {> Post, final score:Int;}`, each file's fields keep their
order and the files are ordered by their path inside the class path:
`typed/rest/Todos.hx` (`score`) comes before `wordpresshx/api/Post.hx` (`id`,
`type`, ...). So the order does not depend on where the project sits on
disk. A generic typedef may hold itself with other parameters, such as
`Box<Box<Int>>`; a typedef that holds itself is refused. A record may not be empty, since PHP would send an empty array as
`[]`, and no value inside may be null. A handler that returns
`Null<Record>` may return null; the route then answers 404:

```json
{"code":"wordpresshx_not_found","message":"Not found.","data":{"status":404}}
```

The adapter reads each path value from the matched path only
(`get_url_params()`), so a query string with the same name cannot override
it, and checks its type again, since another plugin can call the adapter or
change the request: a value of another type, or a string that is not valid
UTF-8, answers 400. The adapter then rebuilds the result as plain PHP arrays,
field by field and item by item, from the values that the private runtime
returns (an anonymous structure, read through `(array)`, and the runtime's
`Array_hx`, read through `->arr`), and checks every value's type. A result
that does not match its declared type at any depth, such as null from a
handler that does not return `Null<Record>`, answers 500. Every array, the
handler's own result included, is read through one private adapter method,
`haxe_items`, which returns the items of an `Array_hx` and null for any other
value. So a handler that returns null for an `Array<T>`, where
[the compiler could not see it](#values-that-can-be-null), answers 500 from the
adapter's own check. The private
compile also checks that each handler returns the answer type the plan
records, so a project macro that rewrites a planned answer fails the
build. An enum abstract's value must be one of its constants, compared
strictly (`( 'publish' === $value || 'future' === $value || ... )`), so a
value cast to the abstract that is none of them, another case, or a numeric
string for an `Int` constant answers 500. The plan records the constants,
in declaration order, and the private compile checks them against the
handler's real type too. Enum abstracts are admitted in answers only: a path
value and a hook argument are still a `String`, `Int` or `Bool`.

Compile errors, each at the line that causes it, with its code:

- a route without a permission ([`WPHX7202`](#wphx7202)), in the object
  form of earlier versions ([`WPHX7201`](#wphx7201)), or without a handler
  ([`WPHX7203`](#wphx7203));
- a path value without a handler parameter ([`WPHX7217`](#wphx7217)), or a
  handler parameter that the path does not name ([`WPHX7218`](#wphx7218));
- a path whose literal text holds a pattern character, such as `(` or `?`, an
  unclosed `{`, an empty pattern or a trailing `/` ([`WPHX7204`](#wphx7204)),
  a value named twice ([`WPHX7205`](#wphx7205)), a pattern that names a group
  ([`WPHX7206`](#wphx7206)) or does not close what it opens
  ([`WPHX7207`](#wphx7207)), and a pattern that uses `\c` or that PHP's PCRE
  refuses ([`WPHX7208`](#wphx7208); the message quotes PCRE's reason and its
  offset in the route pattern it shows). When `php` does not start or fails,
  the build stops with [`WPHX7211`](#wphx7211);
- a duplicate route ([`WPHX7209`](#wphx7209)): two routes with the same
  method that match the same requests, also when their paths differ only in
  the names of their values (`/todos/{id}` and `/todos/{key}`); WordPress
  calls only the first. Two routes with one path and different methods are
  not duplicates;
- two routes with the same method that differ only in the patterns of their
  values, such as `/todos/{id:\d+}` and `/todos/{id:[a-z-]+}`
  ([`WPHX7243`](#wphx7243)): [the typed client](#calling-the-routes-from-typescript)
  names a route by its method, path and value names. Rename one value, such as
  `/todos/{slug:[a-z-]+}`;
- an unreachable route ([`WPHX7210`](#wphx7210)): one that an earlier route
  with the same method matches entirely, such as `/todos/latest` after
  `/todos/{name}`, or `/todos/7` after `/todos/{id}` with an `Int` id.
  WordPress calls the first route that matches, so declare the literal route
  first. WordPress keeps the routes of one path in the place of the first of
  them, so a later `POST /todos/{name}` that joins an earlier
  `GET /todos/{name}` hides a `POST /todos/latest` declared between them;
  the error names the route to move. The check does not compare routes with
  a `{name:pattern}` of their own, and compares a segment that mixes literal
  text and values, such as `v{id}`, only with a `{name}` `String` value in the
  same place and with an identical segment, so it does not find that
  `/todos/v{id}` hides a later `/todos/v1`;
- an invalid `restNamespace` ([`WPHX7212`](#wphx7212); a version
  `v<digits>` is required), a core namespace written
  ([`WPHX7213`](#wphx7213)) or derived from the slug
  ([`WPHX7010`](#wphx7010)), or `restNamespace` without routes
  ([`WPHX7011`](#wphx7011));
- a permission or capability that is not written in the call: a
  `Capability` value made another way, a `cast` included
  ([`WPHX7214`](#wphx7214)), or `Capability.custom` without a literal
  ([`WPHX7008`](#wphx7008)); a custom name outside the alphabet
  ([`WPHX7215`](#wphx7215)); and `Capability.custom` of `exist`,
  `do_not_allow`, or a meta capability that WordPress 7.0 checks for one
  object, such as `edit_post`, or `edit_block` and `edit_template` of
  reusable blocks and templates ([`WPHX7216`](#wphx7216)). For one that
  WordPress turns into a primitive capability when it gets no object, the
  message names that capability and the fix requires it: `edit_users` for
  `edit_user` and the application password capabilities,
  `activate_plugins` for `activate_plugin`. A role or a user level is
  [`WPHX7241`](#wphx7241), and a name one letter from a WordPress capability
  that needs no object is [`WPHX7242`](#wphx7242);
- a handler in the markup package ([`WPHX7020`](#wphx7020)), a parameter
  type other than `Int` and `String`, an enum abstract included
  ([`WPHX7041`](#wphx7041)), a nullable parameter ([`WPHX7039`](#wphx7039)),
  an optional one ([`WPHX7034`](#wphx7034)), and a parameter named like a PHP
  superglobal ([`WPHX7035`](#wphx7035)) or like a variable of the generated
  PHP, such as `request` ([`WPHX7219`](#wphx7219));
- an answer that is neither a record nor an `Array`
  ([`WPHX7220`](#wphx7220)), `Null<Array<T>>` (an empty array is `[]`) and a
  nullable value inside the answer ([`WPHX7039`](#wphx7039)), a value type
  with no JSON encoding such as `Float` ([`WPHX7041`](#wphx7041)), an enum
  abstract over another type ([`WPHX7042`](#wphx7042)), an enum abstract
  that converts `from` its underlying type, so that it can hold a value that
  is none of its constants ([`WPHX7043`](#wphx7043)), that has a constant
  whose value is not a literal ([`WPHX7044`](#wphx7044)), or that has no
  constants ([`WPHX7045`](#wphx7045)), an empty record at any depth
  ([`WPHX7046`](#wphx7046)), an optional field ([`WPHX7047`](#wphx7047)), a
  property or method ([`WPHX7048`](#wphx7048)), a type that contains itself,
  such as a typedef whose field holds it ([`WPHX7049`](#wphx7049)), and a
  settings object ([`WPHX7221`](#wphx7221));
- a handler whose PHP adapter method name collides with another callback
  ([`WPHX7032`](#wphx7032)), a generated permission check, or the adapter's
  `haxe_items` ([`WPHX7031`](#wphx7031));
- a `query` that is not a record ([`WPHX7230`](#wphx7230)) or has no
  fields ([`WPHX7229`](#wphx7229)), a query field of a type that WordPressHx
  does not read from a query string yet, such as `Float`, an `Array` or a
  record ([`WPHX7231`](#wphx7231)), `@default` without the colon of
  `@:default`, which would leave the field required
  ([`WPHX7240`](#wphx7240)), a nullable one instead of `?name`
  ([`WPHX7039`](#wphx7039)), one named like a path value
  ([`WPHX7232`](#wphx7232)), a body field ([`WPHX7233`](#wphx7233)) or a
  value that WordPress reads itself ([`WPHX7234`](#wphx7234)), a
  `@:default` that is not one value of the field's type
  ([`WPHX7235`](#wphx7235)) or on an optional field
  ([`WPHX7236`](#wphx7236)), `query` before a path value or after `body`
  ([`WPHX7237`](#wphx7237)), a second record beside `query`
  ([`WPHX7238`](#wphx7238)), and an optional or nullable `query`
  ([`WPHX7034`](#wphx7034), [`WPHX7039`](#wphx7039)); an enum abstract in
  `query` follows the rules of one in an answer;
- a `body` on a `GET` route ([`WPHX7222`](#wphx7222)), a `body` that is not
  a record ([`WPHX7223`](#wphx7223)) or has no fields
  ([`WPHX7229`](#wphx7229)), a record parameter under another name than
  `body` or `query` ([`WPHX7224`](#wphx7224)), beside `body`
  ([`WPHX7227`](#wphx7227)), or with a path value named `{body}` or
  `{query}` ([`WPHX7228`](#wphx7228)), a `@:default` on a body field,
  which only a query field takes ([`WPHX7239`](#wphx7239)), `body` before a
  path value
  ([`WPHX7225`](#wphx7225)), a body field with the name of a path value
  ([`WPHX7226`](#wphx7226)), an optional or nullable `body`
  ([`WPHX7034`](#wphx7034), [`WPHX7039`](#wphx7039)), and inside the body a
  type with no JSON form such as `Float` ([`WPHX7041`](#wphx7041)), an
  optional field of a nested record ([`WPHX7047`](#wphx7047)), an empty
  nested record ([`WPHX7046`](#wphx7046)), or a type that contains itself
  ([`WPHX7049`](#wphx7049)).

`packages/cli/scripts/test-project-api.py` compiles each mistake and checks
the message and its position, checks the plan of a positive fixture against
a hand-written one (arrays of records and of enum abstracts, a nested record,
an enum abstract over `Int`), and runs the generated adapters against
stand-ins for WordPress and for the runtime's `Array_hx`: the 404 for null,
undeclared fields dropped at every depth, and 500 for a wrong item, a wrong
nested field, a nested list that is null or not an `Array_hx`, or an enum
abstract's value that is none of its constants, in a field, an array, or a
nested record (on the host's PHP and the pinned PHP 7.4 and 8.4 images).
The same run decodes JSON bodies with the generated adapters: a body with
every kind of field, optional fields left out or null, undeclared and
missing fields, a field of another type at each depth, a number with a
fraction or beyond 32 bits for an `Int`, and bodies that are not a JSON
object or not sent as JSON, each with the hand-written answer and the
runtime values that reach the handler. It reads query values with the
generated adapters too: every kind of field sent, left out or null, required
values left out, names the route does not declare, values that WordPress's
schema did not convert, and query names in a JSON or form body, each with the
hand-written answer and the record that reaches the handler, checked before
the body and the path.
`scripts/scaffold/test-plugin-rest.py` builds a plugin with ten `GET`
routes and four write routes, three with query values, checks its generated
PHP against hand-written lines, refuses rewritten plans (among them a core
namespace, a malformed `nullable` flag, a nullable array, an empty nested
record, a `Float` item, a body on a `GET` route, a body field that is not an
identifier, a query field that is a list, a reserved or taken name or a
default of another type, and, in the private compile, a body field of another
type, a query value of another type and another default), and calls the
routes over
HTTP in WordPress 7.0 as a visitor, a subscriber and an author: 200, 400, 401,
403 and 404 as WordPress decides them, 404 from a handler that returns null,
a JSON array of records, 500 for a null `Array`, and 500 for a value cast to
an enum abstract that is none of its constants. It sends the write routes
typed bodies, malformed JSON, ill-typed, incomplete and undeclared fields,
form bodies and the wrong methods, and logs the author in at `wp-login.php`
to send writes with the author's cookies: 200 with the nonce from
`admin-ajax.php?action=rest-nonce`, 401 without a nonce, 403 with a forged
one, and 401 for a `GET` request with `_method=DELETE` and no nonce. It
sends query values from the same Python client: typed values and their
defaults, WordPress's own conversions (`5.0`, `FALSE`, `2.0` for an `Int`
enum), a required value left out or sent only in a JSON body, values of other
types, outside an enum's constants, beyond either end of the `Int` range or
`1e400`, text that is not UTF-8, `DELETE ?force=true`, `force` sent in a JSON
or form body instead, and a `PATCH`
with a path value, query values and a body, and checks the `args` that the
namespace index shows. `benchmarks/measure-costs.py` requires of its plugin's
routes that return `Post`, `Array<Post>` and a record holding them the same JSON,
in WordPress 7.0, as of a plugin written by hand in PHP.

Limits: one namespace per plugin; path values, query values and a write
route's JSON body only; a query value is a `String`, `Int`, `Bool` or enum
abstract, not yet a list, a `Float` or a record (WordPress splits a list
value on commas and spaces, so a list of text has no exact form; for a list,
take one `String` such as `?ids=1,2` and split it in the handler), and only a
query field takes a `@:default`; `addQueryArgs` of `@wordpress/url` sends a
`null` value as an empty one (`?done=`), which WordPress refuses for an `Int`
or a `Bool` and reads as `""` for a `String`, so leave the key out, or pass
`undefined`, to read the default or null; no `Float`,
maps, or optional and nullable values inside an answer, and no `Float`, maps
or nested optional fields in a body; a type that contains itself, such as a
tree of records, is refused for now; a route answers 200 for success, never
201, and the only error a handler can choose is the 404 of a null record
(`wordpresshx-khj.1.42`); a handler cannot tell a field sent as `null` from
a field left out, so a `PATCH` cannot clear a value with `null`; a route
whose handler takes `body` needs a JSON object in every request, at least
`{}`, so `DELETE` options such as `force` belong in `query`; a JSON object with a key twice keeps the last value, as PHP's
`json_decode` does. Haxe code can [call the routes from the block
editor](#calling-the-routes-from-the-block-editor), but not yet from a block's
view script on the public pages (`wordpresshx-khj.2.17`).

### Calling the routes from TypeScript

For a plugin with REST routes, `wphx build` and `wphx dev` also write a small
npm package, `dist/<slug>-client/`: `index.js`, `index.d.ts` and
`package.json`. Code outside the plugin calls the routes through it, with the
types that the Haxe handlers have: a Next.js or React site, a Node script, or
hand-written editor code. It is not part of the plugin's ZIP.

```sh
npm install ../recipe-cards/dist/recipe-cards-client
```

```ts
import { createClient, RestError } from "recipe-cards-client";

const cards = createClient({ url: "https://example.org/wp-json/" });

const { ounces } = await cards.request("GET /convert/{grams}", { grams: 250 });
const recipe = await cards.request("GET /recipes/{id}", { id: 7 }); // the record, or null for the route's 404
await cards.request("POST /recipes", { title: "Soup", tags: [], course: "main" });
```

A route is named by its method and path, as in `Rest.get`. Path values, query
values and body fields go into one object; the build already refuses a name
that is in two of them. `tsc` reports a route that does not exist, a value of
another type, a required value left out, and a field that the answer does not
have. So when a handler's record changes, build the plugin again, and each
caller that no longer fits stops compiling.

A route's name holds the names of its values and not their patterns, so
`Rest.get("/recipes/{slug:[a-z-]+}", ...)` is `"GET /recipes/{slug}"`. It
depends on that one declaration, so a new route never renames another.

**Options.** `createClient` takes:

- `url`: the site's REST root, as `rest_url()` gives it:
  `https://example.org/wp-json/`, or `https://example.org/?rest_route=/` on a
  site with plain permalinks. It is the site's final address, not one that
  redirects. `createClient` throws a `TypeError` for a relative address, for
  one with a user name or password, and for one with another query or a
  fragment;
- `headers`: sent with every request;
- `fetch`: a function to use in place of the global `fetch`.

The third argument of `request` is that of `fetch`, without `method` and
`body`: `signal`, `cache`, `headers`, or `next` in Next.js. TypeScript knows
`next: { revalidate: 60 }` only in a Next.js project, whose types add it. The
client decides about redirects itself.

**Who is calling.** The client holds no secret and knows no login. In a page
of wp-admin, the browser sends the user's cookies, and the script passes the
nonce: `headers: { "X-WP-Nonce": nonce }`. Without it, WordPress treats the
request as a visitor's. A server passes an application password as
`headers: { Authorization: "Basic ..." }`. Keep that on the server: anyone can
read what a browser gets. `index.d.ts` shows which capability a route needs.

**Errors.** `request` returns the answer or throws a `RestError`:

| `kind` | When | `status` and `code` |
| --- | --- | --- |
| `wordpress` | WordPress or the plugin refused the request; `message` and `data` are its own | such as 401 and `rest_forbidden` |
| `answer` | something answered, but not with the route's type: an HTML page, a redirect, a missing field, a value outside a fixed set | the status, which a browser hides for a redirect; no code |
| `network` | no whole answer came; a write may still have run | neither |

The client checks every answer, because another plugin can change it on the
site, and because a site may run another version of the plugin than the client
was built from. The message names the first place that differs, such as
`GET /latest: answer.posts[2].title is not a string`, and never the value.
Fields that the route does not declare are left out. A request that the caller
aborts throws the caller's own reason. A path value that is empty, `.` or
`..`, or that holds a slash which the route's pattern cannot match, throws a
`TypeError` before anything is sent, because it could reach another route. So
does a value whose name the route does not have, in a read or a write, because
an object from elsewhere may hold more than the site should get.

Only a read without `headers` follows a redirect. `fetch` would carry a nonce
to the address that the redirect names, even on another site, and repeat a
`POST` as a `GET`.

**Values.**

| In Haxe | In TypeScript |
| --- | --- |
| `String`; a date is one too | `string`, as the route sends it |
| `Int` | `number`. WordPress refuses a sent one beyond 32 bits; a returned one beyond 2^53 loses its last digits in JavaScript |
| an enum abstract | its values, such as `"publish" \| "draft"` |
| a record, an `Array` | an object type, `Array<...>` |
| `Null<Record>` as the whole answer | `... \| null` |
| an optional body field | `name?: ... \| null` |
| an optional query value, or one with `@:default` | `name?: ...`, with the default in its comment |

The client does not decode text. WordPress stores a title or a term name as
HTML text, so `Fish &amp; Chips` arrives in that form when a route sends the
stored title, and React would show `&amp;`. The build cannot tell such a field
from plain text yet (`wordpresshx-khj.2.8`).

**The package.** Its name is the plugin's slug and `-client`, its version is
the plugin's, and two builds of the same source give the same bytes. It has no
dependencies and needs `fetch`, so Node 18 or a current browser. It is an
ES module only, so a CommonJS file loads it with `await import(...)`.
`package.json` says `"private": true`, so that `npm publish` refuses it, and
names the plugin's license (`wordpresshx-khj.2.9`).

A fixed set is part of the contract: a client that is already deployed refuses
an answer that holds a constant added later. Update the clients before the
plugin sends the new value.

Limits: the records of an answer have no names of their own; write
`type Recipe = Answer<"GET /recipes/{id}">`. A route cannot send paging headers
such as `X-WP-Total`, so return the total in the record. Core's own routes
(`/wp/v2/...`) are not in the client.

`scripts/examples/test-rest-client.py` compiles a hand-written consumer with
`tsc --strict`, with a mistake of each kind that must not compile, renames an
answer's field and requires the unchanged consumer to break, compares two
builds, and runs the client against hand-written answers.
`scripts/examples/test-first-vertical.py` calls the routes of two plugins with
it in WordPress 7.0, as a visitor and as a logged-in administrator.

### Calling the routes from the block editor

Haxe code of the editor package calls a route by the method that serves it.
`Rest.use` reads, in an edit view, a sidebar or another component:

```haxe
import wordpresshx.WordPress.Rest;

public static function edit(props:EditProps<RecipeLink>):BrowserNode {
	return <div {...BlockProps.edit({})}>
		{switch Rest.use(Recipes.find, {id: props.attributes.id}) {
			case Loading: <p>Loading</p>;
			case Failed(error): <p>{error.message}</p>;
			case Loaded(null): <p>There is no such recipe.</p>;
			case Loaded(recipe): <p>{recipe.title}</p>;
		}}
	</div>;
}
```

`Rest.call` sends one request, from an event handler:

```haxe
final rename = () -> Rest.call(Recipes.rename, {id: id, title: title.value})
	.then(recipe -> notice.set('Saved ${recipe.title}'), error -> notice.set(error.message));
```

The path, the method, the values and the answer's type all come from the
route's declaration and its handler, so there is nothing to keep in step. The
second argument is one record of the path values and the fields of `query` and
`body`; leave it out when the handler needs none. A field that is optional
there, or has a `@:default`, may be left out. A value of another type, a
missing or unknown one, a wrong use of the answer, a state that the `switch`
leaves out, and a `then` without its second function are compile errors.

The values may also come from a variable or a state that holds such a record,
for example the filters of a list: `Rest.use(Recipes.list, filters.value)`.
Its fields must have the names that the route takes.

**`Rest.use` is a React hook.** Call it at the top of a component, not in a
condition, a loop or a callback. It sends the request when the component first
shows and again when a value changes, not at each render. The state is
`Loading` until the answer for the present values comes: a late answer for
earlier values, or for a component that is gone, is dropped. `Loaded(null)` is
the route's own 404, which only a handler that returns `Null<Record>` has.

While there is no value to ask for, pass `null`:
`Rest.use(Recipes.find, id == 0 ? null : {id: id})` sends nothing, and its state
is `Loading`. To show another text then, test `id == 0` in the view.

**`Rest.call` is for writes**, and for a read that an event starts. It drops
nothing: after two quick clicks both answers arrive, so disable the button
while a write runs. After a write, show the record that it answers;
`Rest.use` does not ask again by itself. A call that stands alone, without
`then`, is a compile error ([`WPHX7250`](#wphx7250)), because nobody would see its
failure; one that you store in a variable or pass on is yours to use. `then`
gives a promise of what your two functions return, so a second step can follow
it with another `then`.

**Only the editor calls routes this way.** A call in the code that a block's
`viewScript` runs fails the build (`WPHX3504`): it would give every visitor the
list of the plugin's routes, and a cached page can hold an old nonce.

**Errors.** `error.message` is a text to show. `error.kind` is `WordPress` (with
WordPress's `status` and `code`), `Answer` or `Network`, as in the table of the
TypeScript client, or `Value`: a path value is empty, `.` or `..`, or holds a
slash that the route does not take, and nothing was sent.

**What the script holds.** Naming the handler brings none of its code into the
script, only the paths and types of the plugin's routes. The rules are those
of the TypeScript client, by the same code (`assets/rest-client.js`), with
WordPress's `apiFetch` to send: it knows the REST root, sends the user's nonce
and renews an expired one. The script then also depends on `wp-api-fetch`. A
plugin that uses neither function gets the same bytes as before.

A handler of two routes cannot be named (`WPHX7246`), because the two may differ
in their method and permission: give one route a method of its own that calls
the other. Server code calls the handler itself (`WPHX7244`).

`scripts/examples/test-rest-calls.py` compiles the block of
`packages/cli/test/rest-calls`, and a mistake of each kind in it.
`scripts/examples/test-editor-examples.py` uses the block in WordPress 7.0's
editor.

### Routes that agents can call: abilities

WordPress 6.9 and later keep a list of abilities: named actions with a
description, an input and an output, which other plugins, tools and AI agents
find and run ([Abilities API](https://developer.wordpress.org/apis/abilities-api/)).
A route becomes one with an `ability` in its options, the last argument:

```haxe
Rest.get("/recipes/{id}", UserCan(EditPosts), Recipes.find, {ability: {
    name: "find-recipe",
    label: "Find a recipe",
    description: "Returns the title and the cooking time of the recipe with this id. The id is the number that the recipe list gives.",
    showInRest: true
}})
```

The generated plugin calls `wp_register_ability()` with this and with what
the route already says:

| WordPress asks for | Comes from |
| --- | --- |
| name | the plugin's slug, `/` and `name`: `recipe-cards/find-recipe`. Write a verb and a noun; callers depend on the name, so do not change it later |
| input | one object with the path values, the query values and the body fields, with their types, defaults and fixed values |
| output | the record or the list that the handler returns |
| permission | the route's own check |
| category | one for the plugin, with its name and description |
| `readonly` | true for a `GET` route, and not set for a write. It is your promise, made by choosing `Rest.get`: the compiler does not check what the handler does |

A caller chooses by the label and the description. The input's schema has
names and types but no explanations, so the description must also say what
the inputs mean. Both texts are literals, and the plugin translates them, as
it does a page title.

**Who can call it.** Without `showInRest` and `showInMcp`, only PHP code on
the site: `wp_get_ability( 'recipe-cards/find-recipe' )->execute( array( 'id' => 7 ) )`.

- `showInRest: true` lists it at `/wp-json/wp-abilities/v1/abilities`, for
  any logged-in user to read, and runs it at `.../<name>/run`.
- `showInMcp: true` marks it for the server of WordPress's
  [MCP Adapter plugin](https://github.com/WordPress/mcp-adapter), which offers
  abilities to AI agents; without that plugin on the site it does nothing. Any
  logged-in user of that server can read the ability's label and description.
  This was tried once by hand, with version 0.7.4 of that plugin and a script
  as the client; no test repeats it, and no real agent has been tried.

A `Public` route may be an ability, but neither option compiles on it
([`WPHX7265`](#wphx7265)), so that agents cannot call it without a permission
check. A permission such as `UserCan(Read)` allows the option, and also closes
the route to visitors.

**A call over REST** puts the input in `input`. In these examples, `curl` asks
for the user's [application password](https://make.wordpress.org/core/2020/11/05/application-passwords-integration-guide/).
An ability that reads takes `GET` and the query string:

```bash
curl -g --user editor \
  "https://example.com/wp-json/wp-abilities/v1/abilities/recipe-cards/find-recipe/run?input[id]=7"
```

One that writes takes `POST` and a JSON body, here for a
`Rest.patch("/recipes/{id}", ...)` with the name `change-recipe`. The path
value and the body fields are in the same object:

```bash
curl --user editor -H "Content-Type: application/json" \
  -d '{"input": {"id": 7, "vegetarian": true}}' \
  "https://example.com/wp-json/wp-abilities/v1/abilities/recipe-cards/change-recipe/run"
```

Both answer with what the handler returns, as the route does.

**A write** says nothing about its effect unless you do: `destructive: true`
for one that changes or deletes what is there, `idempotent: true` for one
that a second call with the same input does not change further. Without them,
WordPress reports both as `null`, which means unknown. The MCP standard tells
an agent to assume the worst then: that the call may destroy something, and
that a second call may have another effect. An ability that is both
destructive and idempotent takes `DELETE` over REST, with its input in the
query string, and every other write takes `POST`.

**What a call does.** WordPress checks the input against the schema, then the
permission. Then the ability calls the route's own generated method, so the
handler gets the same checked values, and an error keeps its code, such as
`wordpresshx_not_found` for a null record. WordPress answers a wrong input
with `ability_invalid_input`, and a user without the permission with
`ability_invalid_permissions`. An ability differs from its route in these
ways:

- **Numbers and yes/no values of a body.** The route takes only the JSON type.
  WordPress converts an ability's input as it converts a query string, so an
  `Int` may also be `"5"`, `" 5"`, `"1e3"` or `5.0`, and a `Bool` may be `1` or
  `"true"`. A list must be a list in both: text such as `"shop, food"` is
  refused with `rest_invalid_param`.
- **Unknown names.** The route ignores a query value that it does not
  declare; the ability refuses it.
- **Path values.** The schema does not hold a path value's pattern, so a value
  that the path would not match is refused only when the ability runs, with
  `rest_invalid_param`. The ability always calls its own route, also for a
  value that an earlier route with a stricter pattern would have taken.
- **A handler that throws.** WordPress catches the exception, writes nothing
  to the log, and gives the exception's message to the caller, with the code
  `ability_callback_exception`. For the route, the exception stays uncaught.
  So do not put secrets in the message of an exception.

WordPress before 6.9 has no abilities. It never fires the two actions on
which the plugin registers them; a generated plugin asks for WordPress 7.0
anyway.

## Blocks and editor assets

A plugin declares its Gutenberg blocks in `WordPress.plugin`, beside its
hooks, routes, and settings. Each entry of `blocks` is one
`Blocks.staticBlock` or `Blocks.dynamicBlock` call that names the block's
attributes class, its `block.json` metadata, and its views:

```haxe
package typed.news;

import typed.news.editor.Note;
import typed.news.editor.NoteViews;
import wordpresshx.WordPress;

final class Site {
    public static final definition = WordPress.plugin({
        blocks: [
            Blocks.staticBlock(Note, {
                title: "Typed note",
                category: Text,
                edit: NoteViews.edit,
                save: NoteViews.save
            })
        ]
    });
}
```

- **The name.** A block is named after the plugin slug and its attributes
  class, in lowercase words joined by hyphens: `Note` in `typed-news` is
  `typed-news/note`, `FAQItem` is `faq-item`, `HTMLBlock` is `html-block`, and
  `Card2` is `card2`. WordPress stores the name in every post that uses the
  block, so renaming the class renames the block and orphans the posts that
  use it; `name: "typed-news/note"` keeps a name, and gives one when the
  derived one is not valid: a slug that starts with a digit, or a class name
  with an underscore (`My_Card` would be `my_-card`; the error suggests
  `my-card`). A plural acronym splits before its last capital, so `PDFs` is
  `pd-fs`; give it `name:` if you want `pdfs`. Names follow
  Gutenberg's rule, `^[a-z][a-z0-9-]*/[a-z][a-z0-9-]*$`, and the namespace
  `core` is refused, with or without `name:`, because it is WordPress's own
  blocks' namespace. The block's files go
  to `blocks/<the name after the slash>/`. `wphx build` reports the names it
  registers in the `browser-emission` stage.
- **The attributes class.** Each public field is one attribute, and its
  initializer gives the type and the default. A field may hold
  [a fixed set of values](#a-block-attribute-with-a-fixed-set-of-values). A static block's class may live
  in the editor package, because only the editor compile reads its fields; a
  dynamic block's is read by the server too (see
  [Dynamic blocks](#dynamic-blocks)), so it lives outside the editor and markup
  packages, next to `Site`.
- **The views.** `edit` and a static block's `save` are public static
  functions of a class in the editor package, `<entry package>.editor`,
  typed with `EditProps<Attributes>` and `SaveProps<Attributes>`. A static
  block's `deprecations` lists earlier saved forms as
  `Blocks.deprecated(OldNote, {version: "1.0.0", save: ..., migrate: ...})`,
  and its `transforms` turn it into other blocks of the plugin, or them into
  it ([Block transforms](#block-transforms)). WordPress runs a save view
  again to check each stored block, so a save view, and each deprecation's,
  may only read its props and build markup, a deprecation's `migrate` may
  only read the old attributes, and its optional `isEligible` only the
  attributes of the block comment, which WordPress passes to it as
  `CommentAttributes<OldNote>`
  ([when a deprecation is eligible](../gutenberg/README.md#when-a-deprecation-is-eligible)):
  the editor compile reads every function that they can run, and refuses one that writes state, reads
  the clock, the browser or a value that can change, or calls code the
  compiler cannot see (`WPX6122` for a save view, `WPX6123` for `migrate` and
  `isEligible`, reported as `WPHX2002`). The Gutenberg README lists
  [what a save view may do](../gutenberg/README.md#what-a-save-view-may-do),
  the fix for each refusal, and what the check does not cover.
- **The metadata.** `title`, `category` (a `BlockCategory` value, which may
  be written without its type, as `Text`), `description`, `icon`, `keywords`,
  `version`, `supports`, `styles` ([Block styles](#block-styles)),
  `variations` ([Block variations](#block-variations)), and the other fields
  of the Gutenberg block builder (`packages/gutenberg`) go to `block.json`.

Plain `wphx build` (and `check` and `build --dry-run`) then:

1. types the declaration in the server compile, which records each block's
   name, attributes class, and a dynamic block's render function in the
   plugin plan;
2. compiles the editor views with the Gutenberg Genes profile from a packaged
   entry module, `wordpresshx.EditorEntry`, whose `main` registers each block
   in declaration order. It types the same `blocks` list of `Site.hx` again,
   so its errors point at the declaration too: a check of the project API
   fails with its own `WPHX7nnn` code, and any other typing error as
   `WPHX2002`. The plan and this compile must agree on every block's name, order, kind, and
   attributes class, or the build fails as `WPHX3301`;
3. emits `blocks/<name>/block.json` for each block;
4. bundles the strict TSX with the pinned `@wordpress/scripts` 31.5.0 build in
   `asset-build` into one editor script, `editor/editor.js`, after checking
   that every dependency handle is admitted by the `wp70-release` browser
   catalogs (see [Components and script handles](#components-and-script-handles));
   and
5. registers each block from the plugin's generated PHP:
   `register_block_type( __DIR__ . '/../blocks/<name>' )` on `init`.

Every `block.json` names the plugin's block script, as
`"editorScript": "file:../../editor/editor.js"`, and `editor/editor.asset.php`
is the official dependency file of `@wordpress/scripts` with one key added:
`'handle' => 'wphx-<slug>-editor'`. WordPress 7.0 registers a `block.json`
script under the handle its asset file names and reuses a handle that is
already registered (`register_block_script_handle` in
`wp-includes/blocks.php`), so all of the plugin's blocks share the script and
the editor loads it once. Without the handle, each block would register the
same file under its own handle, and the editor would load the script, and
register every block, once per block. The `wphx-` prefix keeps the handle
apart from WordPress's own (`code-editor`, `media-editor`) and from other
plugins'. Every `block.json` also names the plugin slug as its `textdomain`,
whatever the block's namespace (a `textdomain` option other than the slug is
a compile error: `tr` and `trn` translate with the slug), so when the script
depends on `wp-i18n` (a view uses `tr`), WordPress attaches
the script's translations once, with that text domain, and loads a language
pack's file for it,
`wp-content/languages/plugins/<slug>-<locale>-<md5 of editor/editor.js>.json`;
the plugin ships no translation files yet (`wordpresshx-khj.1.59`). One
consequence of the shared script: unregistering one block on the server
leaves its editor registration in place while another block of the plugin
keeps the script loaded. No hand-written JavaScript, `block.json`, or asset
manifest is involved. Two builds of the same project are byte-identical.

WordPress 7.0 also loads every block's editor script in the widgets editors
(Appearance > Widgets and the Customizer's widgets), where it does not allow
`wp-editor` (`wp_check_widget_editor_deps` in `wp-includes/widgets.php` calls
`_doing_it_wrong()`). So the block script may not depend on `wp-editor`: a
block view that uses `PluginSidebar`, for example, fails as `WPHX3504` with
"block editor scripts also load in the widgets editor, where wp-editor is not
allowed; move this to an editor entry". Editor entries have a script of their
own (see [Editor entries](#editor-entries-sidebars-stores-and-code-that-runs-when-the-editor-loads)).

The bundler gets only `PATH`, `TMPDIR`, `NODE_ENV=production`, and private
browserslist and Babel cache settings, the project folder and the paths of its
two reports, so variables such as `BROWSERSLIST` or
`BABEL_ENV`, or a `.browserslistrc` above the temporary directory, cannot change
`editor.js`. A bundle with any other output file, such as a split chunk from a
dynamic import of your own code, fails as `WPHX3505` instead of shipping without
it.

### Components and script handles

The editor compile types the views with every browser HXX catalog of the
`wp70-release` profile in `packages/gutenberg` (each
`wp70-release.<id>.browser-hxx.json` beside the base catalog): today the base
catalog (`Button`, `Notice`), `static-block` (`PlainText`, `ServerSideRender`,
`ToggleControl`), `editor-plugin` and `data-store` (`PanelBody`,
`PluginDocumentSettingPanel`, `PluginSidebar`, `PluginSidebarMoreMenuItem`,
`SelectControl`, `TextControl`, `ToggleControl`). So a block's `edit` view may
use a `ToggleControl`, and `__`
from `wordpress.hx.gutenberg.i18n.I18n`, as the dynamic block of the blocks
lane does. Catalogs that admit the same component agree on its Haxe type,
props, children and import; the Gutenberg profile refuses a compile whose
catalogs disagree (`WPX3202`). A component that no
catalog admits, or a private one, fails as `WPX3207` at the tag.

The bundle may depend only on the script handles these catalogs admit: the
base catalog's packages and JSX runtime, React and ReactDOM, and every handle a
catalog maps a WordPress package to. For `wp70-release` these are `react`,
`react-dom`, `react-jsx-runtime`,
`wp-api-fetch` (for `Rest.use` and `Rest.call`), `wp-block-editor`,
`wp-blocks`, `wp-components`, `wp-core-data`, `wp-data`, `wp-editor`,
`wp-element`, `wp-i18n`, `wp-plugins` and `wp-server-side-render` (for
`ServerPreview`); any other fails as `WPHX3504`.

### React components in TypeScript

An `edit` view or a sidebar can use a React component that is
written in a `.tsx` file of your project. Put the file in a source root, for
example beside the views, and give its type in Haxe:

```tsx
// src/typed/news/editor/StarRating.tsx
import { useState } from "react";

export type StarRatingProps = { stars: number; label: string; onRate: (stars: number) => void };
export function StarRating({ stars, label, onRate }: StarRatingProps) { /* ... */ }
```

```haxe
// src/typed/news/editor/Stars.hx
typedef StarRatingProps = {
	final stars:Int;
	final label:String;
	final onRate:Int->Void;
}

@:jsRequire("src/typed/news/editor/StarRating.tsx", "StarRating")
extern function StarRating(props:StarRatingProps):BrowserNode;
```

```haxe
// in an edit view, with `import typed.news.editor.Stars;`
<StarRating stars={attributes.stars} label="Rating" onRate={next -> EditAttributes.set(props, {stars: next})} />
```

`@:jsRequire` takes the path from the project root, as a block's `style`
does, and then the name of the export. A plain `.ts` file of functions works
the same way.

**Both sides are checked.** A view that passes a wrong or unknown prop is a
Haxe error at that prop. `wphx check`, `build` and `dev` then run TypeScript
(`strict`) on the generated code and your file, so a Haxe type that does not
fit the component fails as `WPHX3509` in the view that uses it:

```text
src/typed/news/editor/NoteViews.hx:15: wphx WPHX3509 [asset-build]: TS2741: Property 'size' is missing in type '{ stars: number; label: string; ... }' but required in type 'StarRatingProps'.
  fix: Make the two agree: correct the Haxe type beside the `@:jsRequire`, the code that uses it, or the TypeScript file.
```

The report has the line when only one tag of that name is in the view's file.
Otherwise, and for a function of a `.ts` file, it names the file alone, because
the generated code does not always have the order of your code. A mistake
inside the `.tsx` file is reported at its own line and column. A
`@:jsRequire` path that names no TypeScript file of a source root is
`WPHX7621`, one in the wrong letter case `WPHX7064`. `wphx check` finds the
same errors. A project without `.ts` and `.tsx` files and without npm packages
under `dependencies` does not run TypeScript.

**React is WordPress's own copy.** The component's `import ... from "react"`
becomes `window.React`, and `editor.asset.php` names the handle `react`, so
hooks and context work across your component and WordPress's.

**What the file may import:** `react`, `react-dom`, WordPress's packages
(`@wordpress/...`, whose script handle must be admitted, as above; only
`@wordpress/element` has types here), the project's [npm
packages](#npm-packages-in-the-editor), and other `.ts` and `.tsx` files of the
project, by a relative path. The limits:

- A `@wordpress` package that WordPress has no script for, such as
  `@wordpress/icons`, is refused (`WPHX3510`).
- A CSS import is `WPHX3509`. Put the CSS in the block's `style`
  stylesheet, which WordPress loads in the editor and on the page.
- A static block's `save` view cannot use the component (`WPX6122`), because
  the compiler cannot see that it only builds markup.
- TypeScript compares only what a view uses. An extern that no view uses, or
  an optional prop of the component that the Haxe type lacks, is no error.
  `any` and `@ts-ignore` in your file turn the check off there, as always.
- A generic component, such as `extern function List<T>(props:ListProps<T>)`,
  fails as `WPX3225`. Declare it for the one type that you use.
- A prop that takes a function which returns markup needs a named function,
  not a lambda.
- A Haxe value that can be null does not fit an optional prop: write
  `tone={tone ?? "calm"}`.
- `.js` and `.jsx` files have no types to check, so they are refused.
- wphx writes no `tsconfig.json` or React types into the project, so your
  editor may mark `import ... from "react"` until you set those up yourself.

`scripts/scaffold/test-plugin-dynamic-block.py` builds such a block, and refuses
a wrong prop, a missing export, a wrong path and the imports above that have no
script or package (the other limits have no test with a TypeScript component), `scripts/scaffold/plugin-dynamic-block-playwright.mjs` uses
the component in the WordPress 7.0 editor, and
`packages/cli/scripts/test-dev-bundle-reuse.py` changes a `.tsx` file while
`wphx dev` runs.

### npm packages in the editor

A view can use a React component, or a function, of an npm package. Install the
package in the project, and give its type in Haxe:

```console
npm install chart-kit
```

```haxe
// src/typed/news/editor/ChartKit.hx
@:jsRequire("chart-kit", "Sparkline")
extern function Sparkline(props:{values:Array<Float>, label:String}):BrowserNode;
```

```haxe
// in an edit view, with `import typed.news.editor.ChartKit;`
<Sparkline values={[3, 5]} label="Sales" />
```

A `.tsx` or `.ts` file of the project imports it as usual, with
`import { Sparkline } from "chart-kit"`. When the package has types, its own or
in an `@types` package, `wphx check` and `build` compare them with the Haxe type
(`WPHX3509`), as for a `.tsx` file. Without types, the extern's type stands
alone in Haxe code: nothing compares it with the package, and an extern for an
export that the package does not have builds without an error and is `undefined`
in the browser. A `.tsx` file then needs a `.d.ts` file in a source root with
`declare module "chart-kit";`.

**Where a package comes from.** Only from the project's `node_modules`, where
npm put it, and only when `package.json` names it under `dependencies`. The
installed version must be the one in `package-lock.json`. The same is checked
for the packages that it uses in turn. A build never uses the network, and never
takes a package that is only installed for wphx itself. That includes
`@babel/runtime`, which many packages use: it comes from the project like any
other, and npm installs it with the package that needs it.

**One React.** `react`, `react-dom`, `react/jsx-runtime` and `@wordpress/...`
stay the scripts that WordPress loads, also inside a package. npm may install
its own copy of React because a package asks for one; the bundle does not use
it. An import that leads to such a copy is refused (`WPHX3510`): wphx looks at
the name in the `package.json` of each package in the bundle, so it also finds
a copy under another name (`npm install view-lib@npm:react`). It does not see
React code that a package has inside its own files.

WordPress 7.0 has React 18.3.1. To let npm refuse a package that needs another
version, install the same one:
`npm install --save-dev react@18.3.1 react-dom@18.3.1`.

**What goes into the plugin.** The code that the script uses, inside
`editor/editor.js`, `editor/extensions.js` or the scripts under `view/`. The plugin's
`third-party-licenses.txt` (see [Installable plugin ZIP](#installable-plugin-zip))
also gets the name, version, license and license text of each package that is
really in those scripts. That can be `@babel/runtime` too: when Babel translates
your own code for older browsers, it can add helper functions of that package.

**Licenses.** A plugin is distributed under the GPL, so the build accepts a
bundled package only under a license whose code may be part of a work under
version 3 of the GPL: `0BSD`, `Apache-2.0`, `BSD-2-Clause`, `BSD-3-Clause`,
`CC0-1.0`, `GPL-2.0-or-later`, `GPL-3.0-only`, `GPL-3.0-or-later`, `ISC`,
`LGPL-2.1-only`, `LGPL-2.1-or-later`, `LGPL-3.0-only`, `LGPL-3.0-or-later`,
`MIT`, `MIT-0`, `MPL-2.0`, `Unlicense` or `Zlib`. With `A OR B` one of them is
enough, with `A AND B` both are needed. With `Apache-2.0` or version 3 of the
GPL or LGPL, the whole plugin can be passed on only under version 3 of the GPL.
Any other license fails as `WPHX3511`. If you know that your plugin may contain
the package, name it in `package.json` with exactly the license that it states:

```json
"wphx": {"licenseExceptions": {"chart-kit": "SEE LICENSE IN EULA.txt"}}
```

wphx reads what a package states about itself. It does not read the license
texts, or find other code that a package copied into its own files.

`WPHX3510` reports, at the `@:jsRequire` or the import that leads to it, a
package that is not under `dependencies`, not installed, a link to another
folder, or of another version than the lock. When TypeScript finds one of these
first, the code is `WPHX3509`. `WPHX3510` also reports a package that needs what
wphx cannot ship:

- CSS, images or other files than JavaScript and JSON. Put a package's CSS in
  the stylesheet that the block's `style` names, and import a file of the
  package that does not import the CSS.
- code that is loaded later (`import()`), because wphx publishes one script;
- `import.meta.url`, the address of the module's file, because a script has none
  and the bundler would write the path on your computer. This holds for your
  own `.tsx` files too;
- an import through a loader of webpack, such as `!!./loader.js!./data.txt`,
  because a loader is a program that would run during the build;
- a file outside the project's `node_modules`, or a `data:` or `file:` address;
- a module of Node, such as `fs`;
- a part of React that WordPress has no script for, such as `react-dom/client`,
  or a WordPress package without a script.

Other limits: a package that uses `lodash`, `moment` or `jquery` by its bare
name, or `@babel/runtime/regenerator`, fails as `WPHX3504`, because WordPress has
scripts for those names and the profile does not admit them yet. A package's
JavaScript goes into the script as it is, only minified; Babel does not
translate it for older browsers. A comment for webpack in an import, such as
`/* webpackMode: "eager" */`, works only with plain values: `true`, `false`,
`null`, a number, a text without a backslash, a list of such texts or a regular
expression. wphx ignores any other, because webpack would run it as a program
during the build.

`wphx dev` builds again after `npm install` or `npm ci`. An edit by hand of a
file in `node_modules` is in the next build, but does not start one.

`scripts/scaffold/test-npm-packages.py` builds such a plugin with packages of its
own and the mistakes above, runs the script with one React, and changes the
packages while `wphx dev` runs. `scripts/scaffold/plugin-dynamic-block-playwright.mjs`
uses a component of a package in the WordPress 7.0 editor.

### Two compiles, one declaration

The server compiles (the typing compile, the private runtime's compile, and
`wphx test`) cannot type browser code, and the editor compile cannot type
server code, yet both read `Site.hx`. So `WordPress.plugin` reads only its own
side in each: the server compile never types `edit`, `save`, or the metadata,
and the editor compile never types the hook callbacks, routes, settings, or
`render`. (A plugin with blocks and editor entries has two editor compiles:
the block script's reads only `blocks`, and the editor extensions script's
only `editor`.) It does still load every module that `Site.hx` imports by name and
type it for JavaScript, so a server module whose code needs PHP or a system
platform (`Sys.time()`, `sys.io.File`, `php.*`) must guard that code with
`#if php` or `#if sys`. A plugin that builds without blocks can fail this way
once it declares one; wphx then puts an error at the import in `Site.hx` before
Haxe's own error:
`src/shop/Site.hx:4: characters 8-25 : shop.server.Orders is server code that
the editor compile types as JavaScript, ...`. And
each compile sees the other side's package as stand-in classes
(`WordPress.stubPackage`, which wphx passes as it passes the markup lane):
before anything loads them, each module of the editor package (in the server
compiles) or the markup package (in the editor compile) is defined as an empty
extern class that carries the static member names of the real file. `Site.hx`
can therefore import a view or a render function by name, with a wildcard, or
not at all. A project macro on the entry point class, such as a `@:build`,
runs in both compiles; only the server compile writes the plugin plan.

A stand-in class is never typed against the real one, so any other use of it is
refused after typing, at the use, with [`WPHX7601`](#wphx7601), such as
"`typed.cards.Kitchen` uses `typed.cards.editor.CardEditor` of the editor
package `typed.cards.editor`, whose code runs in the browser". The member names come from reading the
file's text for `static` declarations, so a member written differently (with
`static` and `function` on two lines) gets Haxe's own "has no field" error
instead, still at the use. The check covers every place a type can appear: a
call, a `new`, a field or parameter type, a local variable's type, a type
parameter such as `Array<NoteViews>`, an enum constructor's argument, a
typedef, a parent class, and a `catch`. A stand-in is made for each `.hx` module below the
package in any source root, sub-packages included; when two source roots have a
module, the one Haxe searches first wins, as in Haxe, where the last `-cp`
comes first; `<Module>.js.hx` stands in for its module in the
editor compile and `<Module>.hx` in the server compiles; and `import.hx` is not
a module.

Editors: `.wphx/bootstrap/project.hxml` still leaves the editor package out of
its `include`, so a plain `haxe` run of it does not type browser code. An
editor uses the configuration that wphx writes instead
([Editor setup](#editor-setup)): its server and editor files pass the same
`WordPress.stubPackage` macro as these compiles, because they are made from
their arguments. Defining types from an init macro, as `stubPackage` does,
is deprecated in Haxe 5, so the move to Haxe 5 will need another way to
stand in for these modules.

A project whose editor package has Haxe modules but whose `WordPress.plugin`
declares no blocks and no editor entries gets the warning `WPHX3507`: no
editor script is built from that code.

### Editor entries: sidebars, stores, and code that runs when the editor loads

`editor` lists what the plugin adds to the block editor besides blocks. Each
entry is one call that names a public static member of a class in the editor
package:

```haxe
final class Site {
    public static final definition = WordPress.plugin({
        editor: [
            Editor.store(TodoStore.store),
            Editor.onLoad(TodoStore.watch),
            Editor.sidebar(TodoPanel.render, {title: "Todo data-store lab", postTypes: ["post"]})
        ]
    });
}
```

- **`Editor.sidebar(view, {title, postTypes, name})`** adds a sidebar with its
  entry in the editor's Options menu. `view` is a function `() -> ReactNode`,
  the sidebar's content; the editor renders it as its own component, so it
  may call hooks. `title` is a literal string, translated with `__` and the
  plugin slug as the text domain, that heads the sidebar and labels its menu
  entry. `postTypes` lists the post types whose editor shows the sidebar,
  each as a name in quotes, such as another plugin's type, or as a
  [post type reference](#post-type-references-and-saved-posts): `Post`,
  `Page` or a post type class of the plugin;
  without it, every block editor that loads the script shows it. The sidebar
  is registered with WordPress's editor plugin registry (`registerPlugin`
  from `@wordpress/plugins`) under the plugin slug and the view's class name
  in lowercase words joined by hyphens, which also names the sidebar:
  `Runway` in `todo-readiness` is `todo-readiness-runway`. WordPress stores
  which sidebar is open and pinned under that name, so
  `name: "todo-readiness-runway"` keeps it when the class is renamed, and
  gives a name when the derived one is not valid (a slug that starts with a
  digit). `wphx build` reports the names in the `browser-emission` stage. The
  Gutenberg SDK function that renders it is
  `wordpress.hx.gutenberg.editor.EditorSidebar.register`.
- **`Editor.metaPanel(postType)`** adds a panel of the editor's
  Document settings that edits the post meta of a post type class of the
  plugin (see [Post types and post meta](#post-types-and-post-meta)), whose
  class has fields and whose `supports` has `Editor`: WordPress opens the
  posts of a type without it in the classic editor, which shows no panels.
  `Editor.metaPanel(Task)` uses the singular label from `PostTypes.of` for
  the heading and the entry in Preferences. For instance, `PostTypes.of(Task,
  {singular: "Work item"})` gives the panel the heading “Work item”. Omit
  `singular` and the label comes from the class name. Pass a literal `title`
  to override it, as in `Editor.metaPanel(Task, {title: "Task details"})`.
  Both the default and the override use `__` with the plugin slug. You can
  also pass just `controls` and keep the default heading.

  The panel has one control per field, in the class's order, labelled with the
  field's label: a text field (`TextControl`) for a `String`, a number field
  (`TextControl` of type number) for an `Int`, a toggle
  (`ToggleControl`) for a `Bool`, and a list to choose from
  (`SelectControl`) for
  [an enum abstract](#a-meta-field-with-a-fixed-set-of-values), whose
  constants the labels name. Each shows the post's value, or the
  field's default when the post stores none, and edits the post through
  core-data's `useEntityProp`, as the editor edits a post: an edit is an
  undo level, marks the post as changed, and is saved with it. An edit
  passes the post's whole meta object with the new value, because core-data
  keeps the edit as given for Redo. The number field writes only a whole
  number from -2147483648 to 2147483647, the meta's REST range: other text,
  such as a fraction, a number out of range or an empty field, stays as
  typed, marked `aria-invalid`, with the help text "Enter a whole number
  from -2147483648 to 2147483647." (translated with the plugin slug), and
  edits nothing.

  `controls` changes the control of some fields, by the class's field
  name. `Hidden` leaves a field out of the panel. It removes the control, not
  the write: a save sends the value that the editor loaded, and the REST API
  still lets every user who may edit the post write the field, so give the
  field an `auth` capability to keep users from writing it. A public static
  function of the editor
  package replaces a field's control: a component that takes the field's
  `MetaControl<T>` (`wordpress.hx.gutenberg.editor.MetaControl`), where `T`
  is the field's type, and returns `BrowserNode`. It receives the field's
  `value` (the post's value, or the default), its translated `label`, and
  `set`, which edits the post as the panel's own controls do and writes only
  a value of the field's type: for an `Int`, only a whole number from
  -2147483648 to 2147483647, so `control.value + 1` at 2147483647 writes
  nothing. The panel renders the component as its own React component, so it
  may call hooks, and only for a user who may write the field. A field that
  `controls` does not name keeps the panel's control.

  Exactly, a control is a public static member of the editor package whose
  type Haxe accepts as `MetaControl<T> -> ReactNode`, for `T` the field's
  type. So besides the usual `public static function` that takes
  `control:MetaControl<T>` and returns `BrowserNode`, a `public static final`
  that holds such a function, a function with a type parameter in place of
  `T`, one whose parameter type has only some of `MetaControl`'s fields, and
  one that returns a `ReactNode` such as a `String` are accepted: React
  renders each of them as it renders the usual one.

  ```js
  // Before: one control of your own means the whole panel by hand.
  registerPlugin("task-board-task-meta", { render: TaskPanel });
  function TaskPanel() {
    const [meta, setMeta] = useEntityProp("postType", "task_board_task", "meta");
    // ...the post type check, each other field's control, the fields the user may write, and then:
    const setEstimate = (value) => Number.isInteger(value) && value >= -2147483648 && value <= 2147483647
      && setMeta({ ...meta, _task_board_estimate: value });
    return <PluginDocumentSettingPanel name="meta" title={__("Task details", "task-board")}>...</PluginDocumentSettingPanel>;
  }
  ```

  ```haxe
  // After: the panel stays generated, and `controls` replaces one control and hides one field.
  Editor.metaPanel(Task, {title: "Task details", controls: {estimate: TaskControls.estimate, done: Hidden}})

  // In a class of the editor package. The estimate is an `Int`, so a control of another type is a compile error.
  public static function estimate(control:MetaControl<Int>):BrowserNode {
      return <div ariaLabel={control.label} role="group">
          <Button ariaLabel={tr("One hour less")} onClick={_ -> control.set(control.value - 1)}>-</Button>
          <span>{Std.string(control.value)}</span>
          <Button ariaLabel={tr("One hour more")} onClick={_ -> control.set(control.value + 1)}>+</Button>
      </div>;
  }
  ```

  A `controls` key that is no field of the class is the error `WPHX7967`, a
  field listed twice `WPHX7006`, a `controls` that hides every field
  `WPHX7619`, and one that is not an object literal `WPHX7620`. A control
  outside the editor package is `WPHX7602`, as for the other entries. The
  editor compile, which types the editor package, refuses a component whose
  `MetaControl<T>` is not of its field's type, or that takes no
  `MetaControl` or returns no node, with `WPHX7618`, at the entry. Inside a
  control the checks of all browser code apply: a component that the
  editor profile does not admit is `WPX3207`.

  The panel shows only the fields that the current user may write in the
  post, which the REST API asks before it saves a value too
  (`current_user_can( 'edit_post_meta', $post_id, $key )`: the user may edit
  the post and has the field's `auth` capability). The generated PHP tells
  the editor which those are: it filters `block_editor_settings_all`, and
  for a post of a type with a panel it adds, under the plugin's own key,
  `wphx_<prefix>post_meta` (`wphx_task_board_post_meta` for `task-board`),
  the post's ID and the list of writable keys. The panel reads only that key
  with `getEditorSettings`, checks its values, and shows no field while the
  answer is missing or names another post. A user who may write no field
  gets no panel at all. The block editor sends the post's whole meta object
  when it saves a change to any value, also the values that the user may
  not write, at the value it read; WordPress skips its check for a value
  equal to a stored row, and the plugin's REST filter for an unchanged
  default (see [A value that did not change](#post-types-and-post-meta)),
  so such a save succeeds.

  The panel is registered with WordPress's editor plugin registry under the
  sidebar name that its post type class would give, then `-meta`: `Task` in
  `task-board` is `task-board-task-meta`. A slug that starts with a digit,
  which no editor plugin name may, gives `my-<slug>-<class>-meta`:
  `my-2fa-shop-task-meta` in `2fa-shop`. WordPress keeps whether the panel
  is open (closed at first) and shown in each user's preferences, under
  `<name>/meta`. A sidebar with that name is the error `WPHX7616`. A type
  without fields is `WPHX7612`, one without `Editor` `WPHX7613`, `Post` or
  `Page` `WPHX7614`, and two panels for one type `WPHX7615`. The Gutenberg
  SDK function that renders it is
  `wordpress.hx.gutenberg.editor.PostMetaPanel.register`, and
  `registerWithControls` for a panel with `controls`. Checked in
  WordPress 7.0 by `scripts/scaffold/test-plugin-meta-panel.py`, including the
  default title in English and German and a panel
  with controls of the plugin's own and a hidden field: the hidden field has
  no control, and a save keeps its stored value; the plugin's controls show,
  edit and save their fields, with Undo and Redo, and one keeps state of its
  own (`useState`) while the panel renders again; one hour more than
  2147483647 writes nothing; a user who may not write the effort gets no
  control of it; the Tab key reaches every control in order, with a visible
  focus; and axe finds no fault in the panels.

  Limits:
  - The panel starts closed for each user, and no option opens it.
  - A save stores a row for every field the user may write, also a default
    the user did not touch, so a later change of a default does not reach
    those posts.
  - Which fields show is decided when the editor loads. A change of the
    user's capabilities shows after a reload; until then, a save that
    changes a field the user may no longer write is refused.
  - A stored value that the REST schema refuses, such as an `Int` outside
    32 bits in a key adopted with `@:key`, reads as null through the REST
    API. The panel shows the field's default. A generated control explains
    when it shows that default because WordPress returned null for the
    saved value. A new post with ordinary defaults gets no warning.
    The number control checks each input as you type. If it shows `1`,
    clearing it and entering `1` again makes no edit. With a default of
    `12`, clearing it and typing `1` then `2` makes an edit at the first digit.
    Saving then replaces the unreadable value even though the final
    number matches the default.
    Editing another field leaves the unreadable value out of the panel's
    REST save. A separate Custom Fields save can still send it back
    (see below). Undoing the first panel edit restores the null. Saving
    then still returns HTTP 500 with `rest_invalid_stored_value`
    (`wordpresshx-g4.12`).
  - There is no panel in the site editor, or where the block editor is off
    (the Classic Editor plugin, `use_block_editor_for_post_type`).
  - If you adopt a key such as `@:key("review_votes")` without a leading
    `_`, check the block editor preferences **before you start editing**.
    If **Custom fields** is on, turn it off and choose
    **Hide & Reload Page**. The reload can discard unsaved changes.
    With the box enabled, the panel can save a new value through the
    REST API and the box can then restore the old value. It also sends
    untouched fields, so an invalid value can pass through the field's
    sanitizer again. Reload the post to check what was stored. Default
    keys start with `_` and stay out of that box (`wordpresshx-g4.13`).
  - A control of your own gets its own field only. `set` returns nothing,
    so a control that must say why a value is not written checks it first.
  - `set` applies its value to the post's meta as the render that gave it
    read it. Call the `set` of the current render, as from an event
    handler: one kept for later, such as in a timer, can undo an edit made
    in between (`wordpresshx-g4.18`).
- **`Editor.store(field)`** registers a typed store with WordPress's
  `@wordpress/data` registry: a public static field of type
  `TypedDataStore<State, Action>`, made with `DataStore.define`.
- **`Editor.onLoad(function)`** calls a public static function `() -> Void`
  once when the script loads, for what the other entries do not declare: a
  subscription, a `@wordpress/hooks` filter, another registration.

The entries run in a second script, the editor extensions script
`editor/extensions.js`, in the order listed. wphx compiles it from the same
packaged entry module, with Genes, in a compile of its own that reads only
`editor`, and bundles it with `@wordpress/scripts`; its dependency file,
`editor/extensions.asset.php`, is published as `@wordpress/scripts` wrote it.
The generated PHP enqueues it on `enqueue_block_editor_assets`, under the
handle `wphx-<slug>-editor-extensions`, in the footer, with the plugin's
translations (its slug as the text domain) when it depends on `wp-i18n`:

```php
public static function enqueueEditorExtensions(): void {
	if ( \wp_script_is( 'wp-edit-widgets', 'enqueued' ) || \wp_script_is( 'wp-customize-widgets', 'enqueued' ) ) {
		return;
	}
	$asset = require __DIR__ . '/../editor/extensions.asset.php';
	\wp_enqueue_script( 'wphx-todo-readiness-editor-extensions', \plugins_url( 'editor/extensions.js', \dirname( __DIR__ ) . '/todo-readiness.php' ), $asset['dependencies'], $asset['version'], array(
		'in_footer' => true,
	) );
	if ( \in_array( 'wp-i18n', $asset['dependencies'], true ) ) {
		\wp_set_script_translations( 'wphx-todo-readiness-editor-extensions', 'todo-readiness' );
	}
}
```

WordPress fires `enqueue_block_editor_assets` in every block editor: the post
editor, the site editor, and the widgets editors of Appearance > Widgets and
the Customizer. The widgets editors enqueue `wp-edit-widgets` or
`wp-customize-widgets` first, and WordPress does not allow `wp-editor` beside
them, which a sidebar needs; so the method skips them, on the same test
WordPress uses for its warning. The script therefore loads in the post editor
and the site editor. `postTypes` is compared with `core/editor`'s current post
type, which in the site editor is the type of the edited entity, such as
`wp_template`; no test covers the site editor yet.

The two scripts are bundled separately, so code that both reach, such as a
class that a block view and a sidebar both use, is in each of them. A store
that `Editor.store` registers is registered only where the editor extensions
script loads; a block view can read it with the same `TypedDataStore` value
(WordPress's data registry finds a store by its key), but not in the widgets
editors, where it is not registered. Keep a block's views independent of the
editor entries' stores, or register the store from code that the block views
run.

Both server and editor compiles read `editor`. The server compile records each
entry in the plugin plan (a sidebar by its name, a store or onLoad function by
its Haxe path); the editor extensions compile types each registration where it
is written, so a view that is not `() -> ReactNode`, an onLoad function that
is not `() -> Void`, and a store field that is not a `TypedDataStore` fail at
the member, as `WPHX2002`. The plan and that compile must list the same
entries in the same order, or the build fails as `WPHX3301`. Compile errors in
`Site.hx` include: an entry that is not one of the three calls, a call outside
`WordPress.plugin({editor: [...]})`, a member outside the editor package (a
markup function, a server class, a lambda), a sidebar without `title`, a
title that is not a literal or has spaces at either end, an unknown option, a
`name` that is not two or more lowercase words, two sidebars with one name, an
empty, repeated or invalid post type, and one store or onLoad function listed
twice.

Limits: `PluginSidebar`, `PluginSidebarMoreMenuItem` and
`PluginDocumentSettingPanel` are the only editor SlotFills, and the sidebar has
no icon option (the catalogs admit no other SlotFill and no icon prop yet);
stores are checked for their type, not for their key;
editor stylesheets are not published (`WPHX3505`); and the store caveat
above.

What checks it: `packages/cli/scripts/test-project-api.py` compiles a plugin
with a store, an onLoad function and two sidebars to a hand-written plan, and
each compile error above to its hand-written message and position;
`packages/cli/scripts/test-editor-entry.py` checks that the block script's
compile registers only the blocks and the editor extensions compile runs only
the three entries, in order, with the sidebar's derived name, its translated
title and its post types, and refuses the wrong types at the member;
`scripts/scaffold/test-plugin-blocks.py` refuses a `PluginSidebar` in a block
view and a block view that imports `@wordpress/notices` (`WPHX3504`);
`scripts/scaffold/test-plugin-dynamic-block.py` gives the blocks lane's plugin
an `Editor.onLoad` entry and a sidebar beside its two blocks and checks, in
WordPress 7.0, that the post editor loads the block script and the editor
extensions script once each and runs the entries, and that Appearance >
Widgets loads only the block script, with no `_doing_it_wrong()` call; and
`scripts/examples/test-editor-examples.sh` builds
[`examples/editor-sidebar`](../../examples/editor-sidebar/README.md) and
[`examples/todo-data-store-lab`](../../examples/todo-data-store-lab/README.md)
with `wphx build`, installs their ZIPs in WordPress 7.0, checks how the
adapter enqueues their script in the post editor and skips it beside
`wp-edit-widgets`, and uses their sidebars in the block editor with
Playwright, including the sidebar's title in German for a German-speaking
user.

### Dynamic blocks

A dynamic block keeps its attributes in the post and renders its front-end
HTML on the server for every request. `Blocks.dynamicBlock` takes the same
metadata and `edit` view as a static block, no `save`, and `render`, a public
static function of the markup package (see the next section) that takes the
attributes as one value of the attributes class and returns `ServerMarkup`:

```haxe
Blocks.dynamicBlock(Card, {
    title: "Typed card",
    category: Widgets,
    edit: CardEditor.edit,
    render: CardView.render
})
```

```haxe
package typed.cards;

@:structInit final class Card {
    public final title = "Untitled";
    public final count = 3;
    public final highlighted = false;
}
```

```haxe
package typed.cards.markup;

final class CardView {
    public static function render(card:Card):ServerMarkup {
        return <section class="typed-card" data-title={card.title}>
            <h2>{card.title}</h2>
            <p>{card.count} items</p>
            <if {card.highlighted}><strong>Featured</strong></if>
        </section>;
    }
}
```

The attributes class of a dynamic block is a record, as a settings class is: a
`@:structInit final class` that extends and implements nothing, with no type
parameters and no static members, whose fields are each `public final`
`String`, `Int`, `Bool` or
[an enum abstract over `String`](#a-block-attribute-with-a-fixed-set-of-values)
with a constant initializer, its default. The editor
writes only public fields to `block.json`, the adapter fills every field of the
record, and in the editor `props.attributes` is a plain object, so a private
field, a method, a field without a default, and a field of another type (a
Haxe `enum`, another abstract over `String`, or `ServerMarkup`, also through a typedef) are
compile errors at the field. Stored attributes can never fill a field of a
brand type such as `ServerMarkup`. The render adapter keeps each attribute in a
PHP variable of the attribute's name, so a field named like a PHP superglobal
(`GLOBALS`, `_GET` and the rest) or like the adapter's own variables
`block_attributes` and `loaded_data` is a compile error at the field too, and
the plan reader refuses a rewritten plan that names an attribute so, or `this`,
with `WPHX3301` before any PHP is written. After the record, `render` may take any of
the plugin's settings classes (see
[Settings in hooks, routes, and render functions](#settings-in-hooks-routes-and-render-functions)).

The server compile types `render` and checks it where it is written: a function
outside the markup package, one that does not take the attributes class first,
one that does not return `ServerMarkup`, one renamed with `@:native`, and one
in the editor package are compile errors there. The plan records the record's
fields, and the build fails as `WPHX3301` unless they are exactly the
attributes, with the same types, of the block's `block.json`. Then:

1. the editor compile registers the `edit` view and, as `save`, WordPress's
   `InnerBlocks.Content`, so the editor stores the block comment with the
   attributes that differ from their defaults and the block's inner blocks,
   and a self-closing comment when it has none
   ([Blocks that hold blocks](#blocks-that-hold-blocks));
2. the reflaxe.php compile of the markup package checks the render function
   again: a public static method that returns exactly `ServerMarkup` (not
   `Null<ServerMarkup>`) and takes exactly the record and the planned
   settings, on its module's primary class, which is neither extern nor
   generic. The adapter calls the PHP class and method named after the Haxe
   path, so neither may be renamed with `@:native`, and no other class or
   method may take those names with `@:native`. Otherwise the build fails at
   that method: as [`WPHX7028`](#wphx7028) for `@:native` or a modifier such
   as `inline`, and as [`WPHX7005`](#wphx7005), a plan that differs from the
   source, for any other difference. The same check applies to hook callbacks of the
   markup package. The same compile also requires that every `return` of the
   render function gives one element at the top of its markup, or
   `Markup.empty()` to render nothing (see
   [Block wrapper attributes](#block-wrapper-attributes));
   and
3. generates a render adapter in `includes/PrivateBridge.php` and registers it
   as the block's `render_callback`:

```php
public static function renderCard($block_attributes = null): string {
	if ( \is_array( $block_attributes ) ) {
		$title = $block_attributes['title'] ?? 'Untitled';
		$count = $block_attributes['count'] ?? 3;
		$highlighted = $block_attributes['highlighted'] ?? false;
		if ( \is_string( $title ) && \is_int( $count ) && $count >= -2147483648 && $count <= 2147483647 && \is_bool( $highlighted ) ) {
			return self::block_wrapper( \Typed\Cards\Markup\Hx_5_typed_5_cards_6_markup_8_CardView::render( array(
				'title'       => $title,
				'count'       => $count,
				'highlighted' => $highlighted,
			) ), 'typed-cards/card' );
		}
	}
	\_doing_it_wrong( 'Typed\\Cards\\PrivateBridge::renderCard', 'Typed Cards (typed-cards): block typed-cards/card received attributes that do not match (string $title, int $count, bool $highlighted); it rendered nothing.', '0.0.0' );
	return '';
}

public static function registerBlocks(): void {
	\register_block_type( __DIR__ . '/../blocks/card', array(
		'render_callback' => array( self::class, 'renderCard' ),
	) );
	\register_block_type( __DIR__ . '/../blocks/note' );
}
```

reflaxe.php represents a record as an array keyed by field name, so the adapter
passes the checked values as one array. WordPress replaces a missing or
schema-invalid attribute with its `block.json` default before it calls the
adapter, but its schema check also accepts `"5"`, `2.0`, and integers wider
than Haxe's 32-bit `Int` for an integer, and `"true"` or `1` for a boolean, and
another caller can pass anything. So the adapter uses the `block.json` default
for a missing or null attribute and otherwise requires exactly the Haxe type: a
PHP string, a PHP bool, or a PHP int within -2147483648..2147483647 (the hook
and REST adapters check an `Int` the same way). When one attribute has another
type, it renders nothing and reports the call with `_doing_it_wrong()` (shown
when `WP_DEBUG` is on); it never writes a raw attribute value. Its defaults are
read from the generated `block.json`, so they are the defaults WordPress uses.
Block bindings can replace attribute values after WordPress's schema check, so
the adapter's own type check, not WordPress's, is what keeps a mistyped value
from the render function. WordPress runs shortcodes over post content after it
renders blocks, so shortcode text in a string attribute expands in element text
as it would in any paragraph, and inside an attribute value such as
`data-title`, where WordPress filters the expansion through kses.

The adapter is named `render` plus the block's name after the slash in
PascalCase (`renderCard` for `typed-cards/card`). PHP method names are
case-insensitive, so two dynamic blocks whose adapters would share a name
(`my-card` and `mycard`), and a hook callback, route handler, or settings
method with the adapter's name, are compile errors at the block.

The adapter of a block without a context class or inner content takes one
parameter, the attributes; one with them also takes WordPress's other two
arguments, the inner content and the `WP_Block` (see
[Block context, inner content, assets and preview](#block-context-inner-content-assets-and-preview)).
The registration uses
`render_callback` rather than a `render` file in `block.json`: the adapter is
an ordinary class method that passes the same PHP quality gate as the other
public files, with no template that echoes output.

#### Block wrapper attributes

Every dynamic block gets core's block wrapper attributes on the root element
of its render function's markup, as a render.php gets them from
`get_block_wrapper_attributes()`: the generated `wp-block-<namespace>-<name>`
class, the additional CSS class from the editor's Advanced panel, and the
classes and styles of the block's `supports`, such as an alignment, colors
and spacing. So the front end shows what the editor shows. Core applies the
generated class and the additional class to a block without `supports` too
(both `supports.className` and `supports.customClassName` default to true). A
block that should not get them turns them off with core's own flags,
`supports: {className: false, customClassName: false}`.

The adapter's `block_wrapper` helper does what a render.php does with its
wrapper element. It calls `get_block_wrapper_attributes()` with the root's
own `class`, `style`, `id` and `aria-label`, so core merges them its own way.
In WordPress 7.0 that is: the root's classes first, then the supports'
classes, without repeats; the supports' style first, then the root's, joined
with `;` and filtered by `safecss_filter_attr`; and for `id` and
`aria-label`, the root's own value replaces the supports' one. So a root
element that writes its own `id` drops the anchor chosen in the editor, as a
render.php with its own `id` does. WordPress's HTML API
(`WP_HTML_Tag_Processor`) reads the root's values and core's result, and
writes each attribute onto the root, escaped. Nothing else in the markup
changes. The markup function itself stays pure. When core is not rendering
a block (`WP_Block_Supports::$block_to_render` names none, as in core's own
`WP_Block_Type::render()` or a direct call of the adapter), there are no
supports to apply and core would warn, so the markup is returned as it is.
Empty markup is returned as it is too. Markup without a tag, which only a
changed build can produce, is returned as it is and reported through
`_doing_it_wrong()`.

The root must be the element WordPress treats as the block. Every `return`
of a render function gives one element at the top of its markup, or
`Markup.empty()` to render nothing (a render.php that prints nothing;
an empty fragment, `<></>`, is the same, but Haxe Formatter 1.18 cannot
format one after `return`). Text, several elements, `<if>` or `<for>` at the
top, a fragment with content, or another function's result there is a
compile error at that return. Put them inside
the root element. Local statements before the return are fine. The rule
reads the markup's syntax, so it runs in the compile of the markup package,
where the HXX parser is; the target-less typing compile replaces markup
bodies with placeholders and has no HXX parser.

```haxe
public static function render(card:Card):ServerMarkup {
	if ("" == card.title) {
		return Markup.empty();
	} else {
		return <section class="typed-card"><h2>{card.title}</h2></section>;
	}
}
```

WordPress 7.0 also writes `supports.anchor` on the server, as the root's
`id`. The blocks lane compares the whole wrapper, anchor included, with a
hand-written render.php for the same `block.json`, so what core applies is
core's decision.

Static blocks get the same supports through `BlockProps.save`, which binds
`useBlockProps.save()`: core saves the classes and styles into the post
content. A save view that does not spread it on its root element loses them,
as in plain JavaScript; no compile check enforces it yet
(`wordpresshx-dzc`).

#### Block context, inner content, assets and preview

A block reads the context that WordPress gives it, such as the post it is
shown with, through a context class, which `context` names:

```haxe
Blocks.dynamicBlock(Card, {
    title: "Typed card",
    category: Widgets,
    context: CardContext,
    style: "assets/card.css",
    viewScript: CardFront.start,
    edit: CardEditor.edit,
    render: CardView.render
})
```

```haxe
@:structInit final class CardContext {
    public final postId = 0;
    public final postType = "";
    public final queryId = 0;
}
```

```haxe
public static function render(card:Card, context:CardContext, content:BlockContent):ServerMarkup {
    return <section class="typed-card" data-post-type={context.postType}>
        <h2>{card.title}</h2>
        <p>Post {context.postId} in query {context.queryId}</p>
        {content}
    </section>;
}
```

- **Context.** The context class follows the rules of an attributes class:
  `String`, `Int` and `Bool` fields with constant defaults. Each field name is
  the context name unless `@:key` sets one. `block.json` lists the names in `usesContext`, in field
  order; writing `usesContext` by hand is a compile error
  ([`WPHX7413`](#wphx7413)), and so is `context` on a static block
  ([`WPHX7403`](#wphx7403)), or a render function that takes a class with
  WordPress's own context values, such as `postId`, that the block does not
  name as its `context` ([`WPHX7411`](#wphx7411)). WordPress's own
  `postId` and `queryId` are `Int` and `postType` a `String`: a field of
  such a name with another type ([`WPHX7056`](#wphx7056)), or one named
  nearly so, such as `postID` or `post_id` ([`WPHX7412`](#wphx7412)), is a
  compile error, since WordPress would never fill it. `render_block()` gives a block `postId` and
  `postType` of the current post; the Post Template block of a Query Loop
  gives each block of an item that item's post; and a parent block gives the
  values its `providesContext` names, such as the Query Loop's `queryId` to
  the blocks inside it (but not to those inside its Post Template, which
  gives only the post). The render function takes the record right after the
  attributes ([`WPHX7408`](#wphx7408)). The adapter reads each value from
  `$block->context`, uses the field's default when the value is missing or
  null, or when no `WP_Block` is passed, and otherwise requires exactly the
  Haxe type, as for attributes: a mismatch renders nothing and is reported
  with `_doing_it_wrong()`. A loader that takes the context receives the same
  checked values and defaults as the render function.
- **Context from a parent block.** Put a shared class beside the plugin
  declaration. Give each field a unique namespaced key. Keep WordPress's
  own field names, such as `postId`, for its own values.

  ```haxe
  @:structInit final class CardContext {
      @:key("nested-cards/title") public final title = "";
  }
  ```

  Set `providesContext: CardContext` on the parent. Its attributes class
  must have a saved `title:String` field. The block comment omits editor-local
  attributes and those extracted from HTML, so neither can supply the value. Set
  `context: CardContext` on the dynamic child. Its render function reads
  `context.title` from `nested-cards/title` or gets `""` outside the parent.
- **Context while editing.** An edit view that needs the card title can
  take the same context class after its usual props.

  ```haxe
  public static function edit(props:EditProps<Shelf>, context:CardContext):BrowserNode {
      return <section {...BlockProps.edit({className: "shelf"})}>
          <h2>{props.attributes.heading}</h2>
          <p>{context.title == "" ? "No card" : context.title}</p>
          <div {...InnerBlocksProps.edit(props, {className: "shelf__items"})} />
      </section>;
  }
  ```

  Gutenberg still calls the registered edit view with one props object.
  The generated adapter reads the declared keys from `props.context` on
  each render. In the editor a missing, null or mistyped value uses its
  field's default. On the server a mistyped value still stops the render.
  Use the declared class as a required second parameter
  ([`WPHX7417`](#wphx7417)) and let Haxe generate its constructor
  ([`WPHX7418`](#wphx7418)). Views that need no context keep their single
  `EditProps` parameter. The saved block stores no copy of its parent's title.
- **Inner content.** A render function that takes a `BlockContent`
  parameter, after the context record and before the loader's result, gets
  WordPress's `$content`: the markup WordPress rendered for the block's inner
  blocks, which core's own blocks print as it is. Server HXX writes it as it
  is in element text and refuses it in an attribute; no `String` becomes a
  `BlockContent`, and it is not `ServerMarkup`, so it needs an element around
  it (`packages/hxx/scripts/test-server.sh`). The adapter passes it only when
  it is a string. The edit view shows and saves the inner blocks as
  [Blocks that hold blocks](#blocks-that-hold-blocks) describes; a render
  function must take `BlockContent` when the edit view shows them, and may
  take it when the inner blocks come only from templates, patterns or
  stored content.
- **Stylesheet.** `style` names a `.css` file of an asset root by its path
  from the project root ([`WPHX7410`](#wphx7410)), named with its exact
  letter case, on every system ([`WPHX7064`](#wphx7064)). wphx publishes it
  as `blocks/<name>/style.css`, and `block.json` names it as `style`, so
  WordPress registers it under `<namespace>-<name>-style` and loads it in the
  editor and on the front end. With a block theme, as in the blocks lane,
  WordPress 7.0 loads it only on a page that shows the block, and prints a
  small one inline; a classic theme may load it on every page. A symbolic
  link in an asset root fails with the project's inputs (`WPHX1008`), text
  that is not UTF-8 fails the build (`WPHX3508`), and wphx checks the plan's
  path again, so a rewritten plan cannot publish a file outside the asset
  roots (`WPHX3301`).
- **View script.** Set `viewScript: CardFront.start` to run a public static
  `() -> Void` function of the editor package ([`WPHX7602`](#wphx7602)).
  On a block theme that loads assets on demand, WordPress runs it once on
  a page that renders the card, even if the page has several cards. A page with only a note runs only the note's entry.

  With one view, the plugin keeps `view/view.js` and the script handle
  `wphx-<slug>-view`. With several, each `block.json` names `view/shared.js`
  and its own entry, for example `view/block-card.js`. Their adjacent
  `.asset.php` files supply the versions, dependencies and handles
  (`wphx-<slug>-view--shared` and `wphx-<slug>-view--block-card`).
  WordPress defers both scripts and loads the shared runtime once. Keep each
  block's private code in its own module. Modules imported by several entries
  travel in the shared file. When two or more entries depend on `wp-i18n`,
  the shared file declares that dependency too, so WordPress can load its
  translation catalog. This can load `wp-i18n` even for another view in the
  plugin. Splitting tiny views can add more runtime bytes than it saves.

  A view that depends on a block editor handle (`wp-block-editor`,
  `wp-blocks`, `wp-components`, `wp-core-data`, `wp-editor`, `wp-plugins` or
  `wp-server-side-render`) fails the build as `WPHX3504`. The same check
  covers the shared code.
- **Preview.** `ServerPreview.of(props)` in an edit view shows WordPress's
  `ServerSideRender` from `@wordpress/server-side-render`: the block renderer
  REST endpoint renders the block with `render_block()`, as the front end
  does, for the attributes being edited, with the edited post as the current
  post, and renders again after an attribute changes. It leaves the attributes
  of block supports out of the request (`skipBlockSupportAttributes`), so the
  editor's own wrapper shows them once. The editor script then depends on
  `wp-server-side-render`, which WordPress 7.0 registers without `wp-editor`,
  so it also loads in the widgets editors. In a Query Loop in the editor the
  preview shows the edited post's context, not the item's. The endpoint
  renders dynamic blocks only. If a static block's edit view uses
  `ServerPreview.of`, the editor compile reports `WPX6147` at the reference,
  including one in a helper it can follow. For a static block, show the
  current attributes in the edit view. If the preview needs a server
  render function, use `Blocks.dynamicBlock`.

A block without these options gets none of them: no `usesContext`, `style`
or `viewScript` in its `block.json`, no file, and the one-parameter adapter.

Limits: `String`, `Int`, `Bool` and enum abstract attributes, and `String`,
`Int` and `Bool` context values only; the
limits of each part above; and what `wphx dev` publishes for blocks and editor
entries is checked (`packages/cli/scripts/test-dev-block-saves.py`), but not in a
browser.

What checks it:

- `packages/cli/scripts/test-project-api.py` compiles a plugin with dynamic and
  static blocks (a render function with settings, attributes classes in the
  editor package and next to `Site`, a name given with `name:`, and the names
  `faq-item`, `html-block`, and `card2`) to a hand-written plan, and each
  compile error above to its hand-written message and position, including the
  stand-in classes: a member the scan saw, one it missed, two source roots, a
  sub-package, `.js.hx` files, and `import.hx`;
- `packages/cli/scripts/test-editor-entry.py` runs the editor compile on a
  fixture whose `Site.hx` imports views, a markup function, and a server class
  of a sub-package that reads WordPress and has a PHP-only body: it compiles,
  registers the two blocks in order, emits none of that server code, and
  refuses a view outside the editor package, a markup function as a view, an
  attributes class in the markup package, a view that calls a markup function,
  and an unknown `block.json` field at their positions;
- `scripts/scaffold/test-plugin-blocks.py` builds a static block plugin and
  checks its files, its `block.json` against a hand-written golden, the
  editor script's dependencies and handle, determinism, the bundler's
  environment, split chunks, the edge-case name `typed-edge/my--note-`, and the
  compile errors of the declaration; and
- `scripts/scaffold/test-plugin-dynamic-block.py`, which it runs, builds a
  plugin with the dynamic card and a static note. The first build checks the
  hand-reviewed goldens in `test/plugin-dynamic-block`. The card's edit
  view has a `ToggleControl`
  with a label translated by `__`, whose `wp-i18n` handle only the
  `editor-plugin` and `data-store` catalogs map, so the editor script depends
  on `wp-components` and `wp-i18n`, and a `ServerPreview`, so it depends on
  `wp-server-side-render`. At this point only the card's `block.json` lists
  `usesContext`, `style` and `viewScript`. The test checks the card's
  `style.css`, the view script with its handle and no dependencies, and the
  ZIP. It checks that no server code reaches `editor.js` and exercises
  the render compile errors in `Site.hx`,
  among them a render function without the context record, the inner
  content before the context, a stylesheet outside the asset roots or
  missing, a view script function in the markup package or one that uses
  `@wordpress/block-editor`, and markup that reads an undeclared context
  value. A second build measures both callbacks together. The installed
  build gives the note its own view entry and checks that the card entry
  plus the shared runtime costs fewer bytes than the combined script.
  The WordPress 7.0 site then checks that WordPress registers both blocks of that
  plugin with one script, `wphx-typed-cards-editor` at its
  `editor/editor.js`, with the plugin's translations; that Playwright inserts
  both through the block inserter, fills them in, and publishes, and that the
  post stores the card's attributes and the note's HTML, the public page shows
  both, and the editor loads the block script and the plugin's editor
  extensions script once each; that WordPress registers the card as dynamic
  with the adapter as its callback; that `render_block()` renders hostile
  attributes escaped and mistyped ones as nothing; that it gives the render
  function given, null and mistyped context values (a numeric string, an
  integer wider than 32 bits, an array) and the inner content of a paragraph
  and of a nested card, each compared with a hand-written render.php
  (`scripts/scaffold/block-wrapper-oracle`) or a hand-written expectation;
  that in a Query Loop each card in the Post Template gets its item's post and
  the card beside it the Query Loop's `queryId`. Separate card and note
  pages load only their own view entry and the shared runtime. Both show
  the German label from the shared script's catalog. The editor previews
  the card's server markup with the edited post as its context and a
  hostile title escaped. It previews the card again after the title
  changes. Only pages with the card load its stylesheet. Editing the card
  changes the public page. Appearance > Widgets loads only the block script,
  with no `_doing_it_wrong()` call in any request of the check.

`packages/gutenberg/scripts/test-static-block.sh` checks the Gutenberg block
builder's own errors.

### Blocks that hold blocks

A static block holds other blocks, its *inner blocks*, through WordPress's
own `useInnerBlocksProps`. The declaration says which blocks may go where,
with `parent`, `ancestor` and `allowedBlocks`, and the views show and save
the blocks. A card list whose children may only be cards:

```haxe
// src/typed/cards/Site.hx
Blocks.staticBlock(CardList, {title: "Card list", category: Design,
    allowedBlocks: [Card], edit: CardListViews.edit, save: CardListViews.save}),
Blocks.staticBlock(Card, {title: "Card", category: Design,
    parent: [CardList], edit: CardViews.edit, save: CardViews.save})

// src/typed/cards/editor/CardListViews.hx
public static function edit(props:EditProps<CardList>):BrowserNode {
    return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({className: "card-list"}), {
        template: [Template.block(Card, {title: "First card"}), Template.block(Card, {title: "Second card"})],
        orientation: Horizontal
    })} />;
}

public static function save(props:SaveProps<CardList>):BrowserNode {
    return <ul {...InnerBlocksProps.save(props, BlockProps.save({className: "card-list"}))} />;
}
```

The same blocks by hand are two `block.json` files and two JavaScript
registrations, with the block names written as strings in several places:

```json
{ "name": "acme/card-list", "allowedBlocks": ["acme/card"], "...": "..." }
{ "name": "acme/card", "parent": ["acme/card-list"], "...": "..." }
```

```js
registerBlockType("acme/card-list", {
  edit() {
    const props = useInnerBlocksProps(useBlockProps({ className: "card-list" }), {
      template: [["acme/card", { title: "First card" }], ["acme/card", { title: "Second card" }]],
      orientation: "horizontal",
    });
    return <ul {...props} />;
  },
  save() {
    return <ul {...useInnerBlocksProps.save(useBlockProps.save({ className: "card-list" }))} />;
  },
});
```

Each mistake there fails without a word: a misspelled or renamed name makes
the inserter stop offering the card, a template attribute such as `titel` is
dropped, and a save view that forgets `useInnerBlocksProps.save` drops the
cards when the post is saved. Here
`wphx build` writes the same `block.json` fields and the same
`useInnerBlocksProps` calls, and refuses those mistakes, and others, where
they are written:

- **Block references.** `parent`, `ancestor` and `allowedBlocks` name the
  plugin's blocks by their attributes classes, also one declared later in the
  list, and WordPress's blocks by name: `allowedBlocks: [Card, Paragraph]`,
  or `CoreBlock.Paragraph`; neither needs an import. The names are the blocks
  WordPress 7.0 registers from a `block.json`. Another plugin's block is
  `ForeignBlock.named("woocommerce/product-image")`, also without an import:
  the compiler checks its form (`namespace/name`, neither `core/` nor a block
  that the plugin declares, `WPX6142`; another name in the plugin's namespace
  is valid, as one vendor's plugins often share one), and whether that plugin
  is installed is known only on the site. A string is a compile error (`WPX6131`), and so
  are a class that is no block of the plugin (`WPX6132`), an empty `parent`
  or `ancestor` or a block named twice (`WPX6134`), and a bare name that is
  both WordPress's and a plugin block's class name, such as `Quote` when the
  plugin has a block `Quote`: write `CoreBlock.Quote` or the class with its
  package (`WPX6133`). WordPress lets an author insert a block where the
  container's `allowedBlocks` names it, or where the block's `parent` names
  the container, or anywhere when neither is set, and `ancestor` must be met
  too; the inserter reads the lists from `block.json`, so the edit view
  passes none. `allowedBlocks: []` is not the same as leaving it out: the
  container then admits only the blocks whose `parent` names it.
- **Inner blocks.** `InnerBlocksProps.edit(props, elementProps, options)`
  in the edit view and `InnerBlocksProps.save(props, elementProps)` in the
  save view are WordPress's `useInnerBlocksProps(elementProps, options)` and
  `useInnerBlocksProps.save(elementProps)`; spread them on the element that
  holds the blocks, which then has no children of its own (`WPX3231`). The
  view's `props` tell the compiler whose inner blocks they are, also when a
  helper of another class makes the call (a helper generic over the
  attributes is `WPX6135`). A block that sets `allowedBlocks`, that
  another block names in `parent` or `ancestor`, or that a template gives
  blocks of its own, must show inner blocks (`WPX6137`); a block that shows
  them must save them (`WPX6138`).
- **Templates.** `template` is a list of `Template.block` entries: the
  block, the attributes it starts with, checked against its class as
  `EditAttributes.set` checks them, and its own entries. WordPress does not
  check a template; here each entry must be a block that the editor lets an
  author insert where the template puts it (`WPX6139`). WordPress's blocks
  take no attributes in a template yet (`WPX6136`). An entry without its own
  entries leaves alone the blocks its block holds; with a list, even an
  empty one, a template that applies again makes them that list.
- **Lock and orientation.** `templateLock` is `All`, `Insert`,
  `ContentOnly`, or `Unlocked`, which writes `false` and lifts the lock of the
  block around it (write `Unlocked`, not `false`); left out, the block's inner
  blocks take that lock, as in WordPress. `orientation` is `Vertical` or `Horizontal`.
- **Dynamic blocks.** A dynamic block's edit view shows inner blocks the same
  way. It has no save view: every dynamic block saves WordPress's
  `InnerBlocks.Content`, so the post stores its inner blocks inside its
  comment, and a block without them stays a self-closing comment. WordPress
  renders them and passes them to the render function, which must then take a
  `BlockContent` and print it ([Inner content](#dynamic-blocks)): an edit view
  that shows inner blocks of a block whose render function takes none is
  `WPX6140`, at the `InnerBlocksProps.edit` call.

The codes are the Gutenberg layer's, listed in
[`packages/gutenberg/README.md`](../gutenberg/README.md#inner-blocks-and-block-references).

Limits:

- the editor's own diagnostics show no error in a view that a block names (see
  [Editor setup](#editor-setup)), and never `WPX6140`: only the builds of
  `wphx build` and `wphx dev` know which render functions take no
  `BlockContent`, from the plugin plan;
  and the server-rendered preview (`ServerPreview`) of a dynamic block shows
  no inner blocks;
- a template holds only the plugin's own blocks and WordPress's, not another
  plugin's, and a project without `WordPress.plugin` (the Gutenberg SDK
  alone) names no block by its class;
- an edit view whose block element spreads `InnerBlocksProps.edit(props,
  {className: ...})` without `BlockProps.edit` compiles, but the editor then
  cannot select the block or apply its supports; no check catches it yet
  (`wordpresshx-dzc`, as for a save view without `BlockProps.save`);
- the template check reads the plugin's own lists: the `parent` and
  `allowedBlocks` of WordPress's blocks (`core/column` belongs in
  `core/columns`) and every `ancestor` are not checked there, and the check is
  stricter than WordPress, which does not check templates at all;
- an attributes class that two blocks share names neither, so neither may be
  referenced or hold inner blocks;
- a block's inner blocks count as shown and saved when any function that the
  compile types calls `InnerBlocksProps.edit` or `.save` with its props,
  apart from those of its deprecations' save views that are not its current
  save view, also a helper that nothing calls;
  and two calls in one view are not refused, though WordPress allows one;
- a template gives no attributes to WordPress's blocks, the edit view cannot
  narrow `allowedBlocks` by an attribute's value, and there are no controlled
  inner blocks (`value` and `onChange`).

What checks it:

- `packages/cli/scripts/test-editor-entry.py` compiles a plugin whose blocks
  hold blocks and checks each `block.json`'s relations and each view's
  `useInnerBlocksProps` call, from a helper too, against hand-written
  expectations, and the compile errors about blocks that hold blocks at their
  positions, among them the bare names `Quote`, `Group`,
  `Button`, `List` and `Image` beside plugin blocks of those names and each
  misuse of `ForeignBlock.named`;
- `scripts/scaffold/test-plugin-inner-blocks.py` builds the six blocks of
  `packages/cli/test/plugin-inner-blocks`, five static and a dynamic shelf,
  checks their `block.json` against hand-written goldens, checks that a shelf
  whose render function takes no `BlockContent` fails the build with
  `WPX6140` at its edit view and changes no output, and in a WordPress 7.0 site
  checks that WordPress registers each with its relations and gives them to
  the editor, that WordPress's own blocks are the `CoreBlock` values and the
  legacy `core/post-comments`, which WordPress registers without a `block.json`,
  and, in Playwright with React's development build and a clean console
  (`plugin-inner-blocks-playwright.mjs`): a block picked in the inserter
  landing only where the relations admit it (WordPress 7.0 puts it at the
  closest such place up the tree, and does not list it where there is none),
  two levels down for an `ancestor`; templates;
  a locked template (nothing inserted, moved or removed, content still
  edited); WordPress's paragraph in a block that admits only it; undo and
  redo of an insertion; the stored posts, a reload and the public pages
  against hand-written markup; a container with `allowedBlocks: []`, which
  admits its children by their `parent` only; a duplicated block (the store
  action of the Duplicate menu item); copy and paste of a block through the
  editor's clipboard handler, with a `ClipboardEvent` as Gutenberg's own
  end-to-end tests send it: refused at the root, accepted in a container
  that admits it; a nested shelf that follows its card's title as it changes
  and a standalone shelf that gets the context default; the dynamic shelf,
  whose paragraphs (one picked in the
  inserter, removed by Undo and put back by Redo) are stored inside its
  comment, reload valid with no invalid-content warning, and appear on the
  public page inside the shelf that its render function prints around them;
  a post stored with a block outside `allowedBlocks`, which WordPress keeps
  when it loads and saves it;
  and a post stored in a block's earlier saved form, which a deprecation
  migrates with its inner blocks.

### Typed block supports: layout and spacing

A block's `supports` turn on WordPress's own controls and styles for it.
`layout` lays out the blocks that a block holds, as a flex row, a grid or a
constrained column, and `spacing` lets an author set its padding and margin.
A flex row that does not wrap, centred, whose orientation an author may not
change, and a box whose padding may be set at the top and bottom only:

```haxe
// src/typed/supports/Site.hx
Blocks.staticBlock(Row, {title: "Flex row", category: Design,
    supports: {layout: {type: Flex, flexWrap: NoWrap, justifyContent: Center, allowOrientation: false}},
    edit: RowViews.edit, save: RowViews.save}),
Blocks.staticBlock(Box, {title: "Spaced box", category: Design,
    supports: {spacing: {padding: [Top, Bottom], margin: [Vertical]}},
    edit: BoxViews.edit, save: BoxViews.save})
```

By hand, the same supports are `block.json` objects whose keys and values
are strings, and the layout's type and its settings sit in two places, its
`default` object and the `allow` settings beside it:

```json
{ "supports": { "layout": { "default": { "type": "flex", "flexWrap": "nowrap", "justifyContent": "center" },
                            "allowOrientation": false } } }
{ "supports": { "spacing": { "padding": ["top", "bottom"], "margin": ["vertical"] } } }
```

WordPress checks none of it: a misspelt value (`"no-wrap"`), a property of
another layout type (`contentSize` on a flex row) and a justification that
the row's orientation does not offer (`"space-between"` in a vertical row)
are ignored when WordPress writes the layout's styles (`wp_get_layout_style`),
with no message. Here the values are names, written without an import, and
the compile refuses those mistakes and the others below where they are
written (`WPX6029`):

- `layout` is `true` (the flow layout), `false`, or `type` (`Flex`, `Grid` or
  `Constrained`) with the properties of that type: `justifyContent`,
  `orientation`, `flexWrap` and `verticalAlignment` for flex;
  `justifyContent`, `contentSize` and `wideSize` for constrained;
  `minimumColumnWidth` and `columnCount` for grid. A property of another type,
  or without a `type`, is an error, and so is a justification or vertical
  alignment that the layout's controls do not offer for its orientation, a
  size that is not `0`, a number with the unit `px`, `em`, `rem`, `%`, `ch`, `ex`, `vw`, `vh`,
  `vmin`, `vmax`, `svw`, `svh`, `lvw`, `lvh`, `dvw` or `dvh`, or one call of `var()`, `calc()`, `min()`, `max()` or `clamp()`, a column count that is not a whole number
  from 1, and a key written twice. The `allow` settings (`allowSwitching`,
  `allowEditing`, `allowJustification`, `allowOrientation`, `allowWrap` and
  the others of the pinned schema) are booleans, and one that the block's
  layout type does not read is an error unless an author can switch to a
  type that does: with `allowSwitching: true`, or, from the flow layout, to
  the constrained one through its "Inner blocks use content width" toggle,
  unless `allowInheriting: false` hides it. `block.json` gets the type and
  its properties under `default`, and the settings beside it. They are the
  layout a new block starts with. An author can change them in the Layout
  panel unless an `allow` setting, or `allowEditing: false`, hides that
  control. Writing `"default"` as in `block.json` is an error that says to
  move its contents up.
- `spacing`'s `padding` and `margin` are `true`, `false`, or the sides an
  author may set (`Top`, `Right`, `Bottom`, `Left`) or the axes (`Vertical`,
  `Horizontal`), not both, not empty and not repeated; `blockGap` is a
  boolean.
- A block with `layout` must hold blocks (`WPX6144`), must be static for now
  (`WPX6145`: WordPress puts a dynamic block's layout classes on the first
  element that its render function writes, which WordPressHx does not check
  yet), and its save view must write the
  inner blocks in the block's own element (`BlockProps.save`) or in an
  element whose class WordPress can find (`WPX6146`). WordPress gives the
  layout classes to the first element of the block whose class contains the
  class of the last element with a class before the inner blocks, so an
  element inside the block such as `{className: "gallery__items"}` gets
  them. An element without a class, one whose class the block's own
  `wp-block-<namespace>-<name>` class contains (WordPress would match the
  block's own element first), and props that the compiler cannot read in the
  call (also a variable holding `BlockProps.save(...)`) are errors. The check
  cannot see every class that WordPress compares: another class on the
  block's own element, a class of an element before the inner blocks, or a
  class an author adds, such as an additional CSS class or `alignwide`, that
  contains the inner element's class still moves the layout classes to that
  element. Give the inner element a class prefixed with the block's name,
  such as `"gallery__items"`, which those rarely contain. Save views of
  `deprecations` are not checked: a post stored in an earlier form keeps the
  layout classes where that form puts them until the block is saved
  again. If posts already store the block, keep the old save view in
  `deprecations`, since a class added to the element changes the saved
  markup.

The codes are the Gutenberg layer's, listed in
[`packages/gutenberg/README.md`](../gutenberg/README.md#layout-and-spacing-supports).

Limits:

- `shadow`, `background`, `position`, `ariaLabel` and `interactivity` are not typed yet
  (`wordpresshx-sdk-065.11`); the profile knows them, and the compile refuses
  them (`supports.shadow` is not typed yet);
- the constrained and flow layouts, `blockGap`, and the `allow` settings
  other than `allowOrientation` are checked at compile time only;
- flow and constrained controls, the content width, and `blockGap` depend on
  the theme's `theme.json` (`settings.layout`, `settings.spacing.blockGap`).
  A classic theme shows none of them. Flex and grid work in any theme;
- `blockGap` takes no sides, grid's `rowCount` (which WordPress reads but the
  pinned schema does not list) is refused, and a dynamic block cannot have
  `layout` (`wordpresshx-sdk-065.12`);
- the editor shows the spacing controls only when the theme turns them on
  (in its `theme.json`, as Twenty Twenty-Five does, or with
  `appearance-tools`), and behind the Dimensions panel's options menu, since
  `__experimentalDefaultControls` is not typed;
- on the public page, WordPress adds `is-nowrap`, `is-content-justification-*`
  and `is-<orientation>` only from a layout that an author saved, not from the
  supports' defaults, as it does for its own blocks; the editor adds them
  from the defaults too.

What checks it:

- `packages/cli/scripts/test-editor-entry.py` compiles a plugin with the
  flow, flex, constrained and grid layouts and spacing sides and axes, and
  checks each `block.json`'s `supports` against hand-written expectations,
  and 24 compile errors at their positions, one for each mistake above;
- `scripts/scaffold/test-plugin-block-supports.py` (the `supports` lane)
  builds the static blocks of `packages/cli/test/plugin-block-supports`
  (among them a flex row, a grid gallery whose blocks sit in an element inside it, and a
  box with padding and margin sides), checks their `block.json` against
  hand-written goldens, and in a WordPress 7.0 site with Twenty Twenty-Five
  checks that WordPress registers the supports and gives them to the editor,
  and, in Playwright with React's development build and a clean console
  (`plugin-block-supports-playwright.mjs`): the row's Layout panel with the
  justification control and the wrap toggle off and no orientation control,
  the gallery's minimum column width of 16rem, and the box's padding and
  margin controls without a left, right or horizontal input; the layout
  classes and computed styles on the row and on the gallery's inner element,
  not on the gallery's own, in the editor and on the public page, with the
  layout rules that WordPress writes for them; and the box's spacing stored
  in its comment and written as inline styles, against hand-written markup.

### A block attribute with a fixed set of values

An attribute can have the type that names the values of
[a meta field](#a-meta-field-with-a-fixed-set-of-values), an enum abstract over
`String`, in a static and in a dynamic block:

```haxe
enum abstract Shelf(String) {
    final Fiction = "fiction";
    @:label("Non-fiction") final NonFiction = "non-fiction";
}

@:structInit final class BookCard {
    public final shelf = Shelf.Fiction;   // the default
}
```

The edit view offers the constants in a list, and the views and the render
function read constants:

```haxe
// editor/BookViews.hx
<SelectControl {...EditAttributes.selectControl(props, attributes -> attributes.shelf)} label={tr("Shelf")} />

// markup/BookCardView.hx
final room = switch card.shelf {          // a constant left out is a compile error
    case Fiction: "Main hall";
    case NonFiction: "Reading room";
};
```

Written by hand, the words are in `block.json`, again with their labels in the
edit view, and in each comparison in the edit view and in PHP:

```jsx
<SelectControl __next40pxDefaultSize label={ __( 'Shelf', 'library' ) } value={ attributes.shelf }
    options={ [ { label: __( 'Fiction', 'library' ), value: 'fiction' }, { label: __( 'Non-fiction', 'library' ), value: 'non-fiction' } ] }
    onChange={ ( shelf ) => setAttributes( { shelf } ) } />
```

- `block.json` gets the words as the attribute's `enum`.
- `EditAttributes.selectControl` gives a `SelectControl` its value, its options, in the
  type's order with the labels of a meta panel's list, and the function that
  writes the choice. `EditAttributes.set(props, {shelf: NonFiction})` writes a
  constant from any other control.
- A stored word that the set does not have, from another version of the plugin
  or an edit by hand, is the attribute's default in the views and in the render
  function. WordPress does the same when it parses or renders the block; the
  plugin also does it where WordPress does not check: a word that a script
  writes into the editor, an array of constants, and other PHP code that calls
  the render callback.
- **The editor loses such a word without a notice.** When somebody changes any
  block of the post and saves, WordPress writes every block again, and the
  default takes the place of the unknown word in all of them. A save that
  changes no block, such as one of the title, keeps the post's text as it is.
  So do not remove a constant while posts may hold its word.
- One unknown item in an array of constants makes the whole array read as its
  default. The stored array stays, also when the post is saved, until code sets
  the attribute; what is set then replaces all of it.
- A static block stores the HTML of its save view, so when you remove a
  constant, a post that stores its word also holds HTML that the save view no
  longer writes. WordPress then calls the block invalid, as after any change of
  a save view: keep the old class and view as a
  [deprecation](../gutenberg/README.md#when-a-deprecation-is-eligible).

In a dynamic block, the compile errors are those of a meta field. In a static
block, some have a `WPX` code instead, such as `WPX6015` for an enum abstract
over `Int`. A Haxe `enum` in a dynamic block
is [`WPHX7056`](#wphx7056), which prints it as an enum abstract. A static
block's attribute may also be an `Array` of constants, for which `block.json`
has no `enum`.

A function of the markup package cannot have a constant as a parameter or a
local: give it the attributes, as in `room(card)`, and read `card.shelf` there.

`scripts/scaffold/test-plugin-meta-panel.py` uses one set for a meta field, a
static and a dynamic block in WordPress 7.0: it chooses a day in each block,
saves, reloads and reads the public page, opens blocks with an unknown stored
day, and saves their post without and with a change of a block.

### Block styles

A block's `styles` are the alternatives an author picks in the editor's
Styles panel; each adds the class `is-style-<name>` to the block, which the
block's `style` stylesheet or the theme styles. A badge with a plain style,
the default, and a framed one:

```haxe
Blocks.staticBlock(Badge, {title: "Styled badge", category: Design,
    style: "assets/badge.css",
    styles: [{name: "plain", label: "Plain", isDefault: true}, {name: "framed", label: "Framed"}],
    edit: BadgeViews.edit, save: BadgeViews.save})
```

By hand that is `block.json`'s `styles`, or a `register_block_style` call in
PHP for each style:

```json
{ "styles": [{ "name": "plain", "label": "Plain", "isDefault": true }, { "name": "framed", "label": "Framed" }] }
```

```php
register_block_style( 'acme/badge', array( 'name' => 'framed', 'label' => __( 'Framed', 'acme' ) ) );
```

Neither checks the styles before the editor runs: a name with a space, such
as `"framed box"`, adds two classes, `is-style-framed` and `box`
(`register_block_style` refuses it only when the site runs, with
`_doing_it_wrong()`); of two styles with one name the editor keeps the first
(`getUniqueItemsByName` in the blocks store); of two defaults it shows the
first as chosen (`getDefaultStyle`); and on a block with
`supports: {customClassName: false}` the panel still offers the styles, but
the block has no `className` attribute to store the chosen one in, so it is
gone after a save.

Here these are compile errors (`WPX6035`) at the style, or at `styles` for
the whole list:

- a name that is not ASCII letters, digits, `-` and `_`;
- a name that ends with `-`, has `--` before a digit, or starts with
  `default` (other than `default` itself): WordPress reads those classes
  differently, so a theme's styles for the style in `theme.json`
  (`styles.blocks.<block>.variations.<name>`) would not apply;
- the name `default` on a style that is not the default (the editor and
  WordPress take `is-style-default` for no style);
- a name written twice, and a second `isDefault: true`;
- styles on a block whose `supports.customClassName` is `false`;
- `styles` that is not an array literal (for a stylesheet's path, the fix
  names the `style` option), and an empty list;
- a key other than `name`, `label` and `isDefault`: a CSS key such as
  `inlineStyle`, whose CSS belongs in the block's `style` stylesheet under
  `.wp-block-<namespace>-<name>.is-style-<style>`, or a misspelt one such as
  `lable`;
- a key set twice, a style without a `name` or `label`, a name or label that
  is not a string literal (a label in `tr`, which WordPress does not need:
  it translates `block.json` labels itself) or is single-quoted with `$`, a
  blank label or one with a control character, and an `isDefault` that is
  not `true` or `false`.

`block.json` gets the list in the order written, with `isDefault` only on
the default style; WordPress translates the labels with the block's text
domain (`block-i18n.json` lists `styles[].label`), not checked in WordPress.

The editor shows the default style as chosen while the block has no
`is-style-` class, so a block left at the default stores no class. Choosing a
style replaces the block's `is-style-` class in its `className` attribute,
which `BlockProps` writes on the block's element in the editor and in the
saved HTML. In the editor the element also carries
`is-style-<name>-<clientId>`, which the editor adds to scope a theme's
`theme.json` styles for the style; it is not stored.

Limits:

- a style's CSS goes in the block's `style` stylesheet (`inline_style` and
  `style_handle` are not typed);
- no styles for WordPress's or other plugins' blocks (`register_block_style`
  on a block this plugin does not declare);
- choosing the default style after another stores `is-style-<default>`, as
  the editor does for core blocks (read from `replaceActiveStyle`, not
  tested). So write the default's CSS for both a block with no `is-style-`
  class and `.is-style-plain`. Renaming a style leaves stored posts with the
  old class;
- a dynamic block takes `styles` the same way, and its `block.json` is
  checked; the generated wrapper attributes (`get_block_wrapper_attributes()`)
  carry the class; not checked in WordPress.

What checks it: `packages/cli/scripts/test-editor-entry.py` (the `styles` of
a static and a dynamic block in `block.json` against hand-written
expectations, and 21 compile errors at their positions, one for each mistake
above) and, in WordPress 7.0, the `supports` lane
(`scripts/scaffold/test-plugin-block-supports.py`) on a static block:
WordPress registers the badge's styles and gives them to the editor; the
Styles panel lists Plain and Framed with Plain chosen; choosing Framed adds
`is-style-framed` to the block in the editor, in the stored post
(`{"className":"is-style-framed"}`) and on the public page; and a badge left
at the default stores no class, against hand-written markup.

### Block variations

A block's `variations` are ready-made versions of it that the editor offers:
each sets some of the block's attributes, and may start the block with inner
blocks. A panel whose default variation, a note panel, starts with a
paragraph; a warning panel that the inserter and the toolbar's switcher offer;
and a quiet panel that only the switcher offers:

```haxe
Blocks.staticBlock(Panel, {title: "Varied panel", category: Design,
    allowedBlocks: [Paragraph, Heading],
    variations: [
        {name: "note", title: "Note panel", icon: "info", attributes: {tone: "note"},
            innerBlocks: [Template.block(Paragraph)], isActive: ["tone"], isDefault: true},
        {name: "warning", title: "Warning panel", icon: "warning", attributes: {tone: "warning", columns: 2},
            innerBlocks: [Template.block(Heading), Template.block(Paragraph)],
            scope: [Inserter, Transform], isActive: ["tone"]},
        {name: "quiet", title: "Quiet panel", attributes: {tone: "quiet"}, scope: [Transform], isActive: ["tone"]}
    ],
    edit: PanelViews.edit, save: PanelViews.save})
```

`Panel` is the attributes class, with `tone = "plain"` and `columns = 1`.
In `Site.hx`, write `Template.block` without an import, as `Paragraph` is
written: the server compile also reads `Site.hx` and has no Gutenberg types,
so importing `Template` there fails `wphx build` with `Type not found`.

Variations set the attributes of one block. Block styles (`styles`, which
`theme.json` calls style variations) only add `is-style-<name>`. Block
transforms ([Block transforms](#block-transforms)) turn one block type into
another. The switcher's "Transform to" lists both: a block transform replaces
the block with another block type; a `Transform` variation keeps the block and
sets its attributes. `isDefault: true` on an `Inserter` variation replaces the
block's own inserter item.

By hand that is `block.json`'s `variations`, or a `registerBlockVariation`
call in the editor script for each variation:

```json
{ "variations": [
  { "name": "note", "title": "Note panel", "icon": "info", "attributes": { "tone": "note" },
    "innerBlocks": [ [ "core/paragraph" ] ], "isActive": [ "tone" ], "isDefault": true },
  { "name": "warning", "title": "Warning panel", "icon": "warning", "attributes": { "tone": "warning", "columns": 2 },
    "innerBlocks": [ [ "core/heading" ], [ "core/paragraph" ] ], "scope": [ "inserter", "transform" ], "isActive": [ "tone" ] }
] }
```

```js
registerBlockVariation( 'acme/panel', { name: 'quiet', title: 'Quiet panel', attributes: { tone: 'quiet' }, scope: [ 'transform' ], isActive: [ 'tone' ] } );
```

Neither is checked against the block before the editor runs, and each
mistake fails without a word (read from the pinned Gutenberg; only the
correct forms are tested in WordPress):

- an attribute that the block does not have, such as `tones`, is dropped
  when the variation is inserted (`__experimentalSanitizeBlockAttributes`);
- a value of the wrong type, such as `columns: "2"`, is stored in the post,
  and after a reload the block has its default instead, as the parser drops
  a value whose type is not the attribute's;
- an `isActive` attribute that the variation does not set never matches, so
  the toolbar never shows the variation as active (`getActiveBlockVariation`);
  of two variations whose `isActive` attributes have the same values, it
  shows only the first; an array attribute matches only until a reload, as
  the editor compares arrays by identity (`matchesAttributes`); and an
  attribute of the local role, which WordPress does not save, matches only
  until a reload too;
- `innerBlocks` on a variation that only the toolbar's switcher offers are
  never created, as the switcher sets only the attributes
  (`onBlockVariationTransform`); and a template that the edit view locks
  with `templateLock: All` or `ContentOnly` replaces a variation's inner
  blocks with its own (`useInnerBlockTemplateSync`);
- a misspelt scope, such as `"inserters"`, offers the variation nowhere;
- of two variations with one name the editor keeps the first
  (`getUniqueItemsByName`); and of two defaults without `isActive`, a block
  that no variation matches shows the first as active in the inspector's
  variation control (`getActiveBlockVariation` for the `transform` and
  `block` scopes), while a variation picker takes the last
  (`getDefaultBlockVariation`).

Here each is a compile error. `attributes` are checked against the block's
attributes class as `EditAttributes.set` checks a value; `innerBlocks` are
`Template.block` entries, as a template's, under the same rule
(`WPX6139`: each must be a block that `allowedBlocks` and `parent` let an
author insert there; `WPX6137`: the block's edit view must show inner
blocks); `scope` is a list of `VariationScope` values (`Inserter`, `Block`,
`Transform`); and `isActive` names attributes. The other mistakes are
`WPX6036`, at the variation or the value:

- `variations` that is not an array literal (such as a PHP file's path,
  which `block.json` also takes) or is empty;
- a variation that is not an object literal, sets a key twice, lacks a
  `name` or `title`, or has a key other than `name`, `title`, `description`,
  `icon`, `attributes`, `innerBlocks`, `scope`, `isActive` and `isDefault`
  (`category`, `keywords` and `example` are "not typed yet");
- a `name`, `title`, `description` or `icon` that is not a non-empty string
  literal, or is single-quoted with `$`; a blank title or description, or
  one with a control character; an `icon` that is not a Dashicon-style name
  (lowercase, with `-`);
- in `attributes` and in the attributes of an `innerBlocks` entry: an
  attribute that the block does not have (an attribute that a support adds,
  such as `className`, gets its own message), one set twice, a value of
  another type (the fix names the constants of a closed set), `null`, a value that
  is not a literal or an inline constant (`block.json` holds it as written),
  a value with a type conversion or an untyped block anywhere in it, which
  would skip the type check, and a value that comes out in `block.json` as
  another type than the attribute's (a value checked against a weak type,
  or an inline constant made with a conversion);
- `innerBlocks` on a variation whose `scope` has no `Inserter`, and
  `innerBlocks` that differ from a template locked with `templateLock: All`
  or `ContentOnly`, written as a name, in the edit view of the block or of a
  plugin block inside them: another block at some place, another number of
  blocks, or blocks inside an entry that the template writes with an empty
  list, which WordPress empties;
- `scope` that is not an array literal, is empty, names a scope twice, or is
  `[Block]` alone: `Block` is the variation picker of a block's placeholder,
  which a WordPressHx block does not show, so the variation would be offered
  nowhere;
- `isActive` that is not an array of string literals or is empty; a name in
  it written twice, that is not an attribute of the block, that the
  variation's `attributes` do not set, that is an array attribute, or that
  has the local role; and two variations whose `isActive` attributes are the
  same and have the same values (the block toolbar, which reads the
  variations of every scope, shows only the first);
- a name written twice, two defaults without `isActive` whose scopes share
  `Block` or `Transform` (a variation without `scope` has `Inserter` and
  `Block`; defaults that share only `Inserter` are accepted, as the inserter
  lists them all and leaves out the block), and an `isDefault` that is not
  `true` or `false`.

`block.json` gets the variations in the order written, with `isDefault`
only on the default. An `innerBlocks` entry
is WordPress's `[name]`, `[name, attributes]` or
`[name, attributes, inner blocks]`. A value of an enum abstract is its word,
and one of a Haxe `enum` its `@:wpValue` string. WordPress registers the variations from `block.json`
and gives them to the editor; it translates `title` and `description` with
the block's text domain (`block-i18n.json`), not checked in WordPress.

In the editor:

- the inserter lists each variation whose `scope` has `Inserter` (a variation
  without `scope` has `Inserter` and `Block`), and leaves out the block
  itself when one of them is the default;
- inserting a variation gives the block its `attributes` and creates its
  `innerBlocks`;
- the toolbar's block switcher is labelled with the title of the active
  variation: the one whose `isActive` attributes all have the values that
  its `attributes` set, the one with the most of them winning;
- the switcher's menu offers the variations whose `scope` has `Transform`,
  except the active one; choosing one sets its `attributes` and keeps the
  blocks that the block holds;
- `Block` is the scope of the variation picker that a block's placeholder
  shows (`BlockVariationPicker`), which a WordPressHx block does not show
  yet, so `Block` counts only beside `Inserter` or `Transform`.

Limits:

- `isActive` takes attribute names only: no function, and no path into an
  object attribute such as `"query.postType"`;
- a variation sets the block's own attributes only, not those that supports
  add, such as `className`, `style` or `layout`;
- the locked-template check reads a `templateLock` written as `All` or
  `ContentOnly` on the call, not one held in a variable;
- an `innerBlocks` entry gives no attributes to WordPress's blocks, and
  holds only the plugin's blocks and WordPress's, as a template does;
- no `category`, `keywords` or `example` (`wordpresshx-sdk-065.16`); no
  `tr`, as WordPress translates `block.json` itself;
- no variations for WordPress's or other plugins' blocks
  (`registerBlockVariation` on a block that this plugin does not declare),
  and no variations added at run time (`get_block_type_variations`);
- in the inserter, an item whose icon is a Dashicon has the icon's glyph
  first in its accessible name, as WordPress draws Dashicons with CSS
  generated content; this is WordPress's behaviour for any Dashicon icon;
- a dynamic block takes `variations` the same way, and its `block.json` is
  checked; not checked in WordPress.

What checks it: `packages/cli/scripts/test-editor-entry.py` (the
`variations` of a static and a dynamic block in `block.json` against
hand-written expectations, with string, number, boolean, enum and array
values, inner blocks with and without attributes, and two defaults in the
inserter, and 53 compile errors at their positions for the mistakes above)
and, in WordPress 7.0, the `supports` lane
(`scripts/scaffold/test-plugin-block-supports.py`) on a static panel with
three variations, Note panel without a scope and the default, Warning panel
for `Inserter` and `Transform`, and Quiet panel for `Transform` (all three
`isActive: ["tone"]`):
WordPress registers them and gives them to the editor, whose blocks store
holds the three; the inserter, browsed and searched for "panel", lists Note
panel and Warning panel, and not the block itself or Quiet panel; inserting
Note panel gives a panel with its tone and a
paragraph, and Warning panel one with its tone, two columns, a heading and a
paragraph; the toolbar's switcher of the note panel is labelled Note panel
and offers Warning panel and Quiet panel; choosing Quiet panel sets its tone
and keeps the paragraph, and the switcher is then labelled Quiet panel and
offers Warning panel; and the stored post, the reloaded editor and the public
page hold both panels, against hand-written markup.

### Block transforms

A static block's `transforms` turn it into another block of the plugin, or
another block into it, from the toolbar's block switcher ("Transform to").
A label that becomes a list of one label, several labels that merge into one
list, and a panel that becomes a frame and keeps the blocks it holds:

```haxe
Blocks.staticBlock(Label, {title: "Label", category: Text,
    transforms: {to: [{block: LabelList, transform: LabelTransforms.listOf}]},
    edit: LabelViews.edit, save: LabelViews.save}),
Blocks.staticBlock(LabelList, {title: "Label list", category: Text,
    transforms: {from: [{block: Label, transform: LabelTransforms.merge}]},
    edit: LabelListViews.edit, save: LabelListViews.save}),
Blocks.staticBlock(Panel, {title: "Panel", category: Design,
    transforms: {to: [{block: Frame, transform: LabelTransforms.frameOf}]},
    edit: PanelViews.edit, save: PanelViews.save})
```

```haxe
// src/acme/editor/LabelTransforms.hx
final class LabelTransforms {
    public static function listOf(label:Label):LabelList return {labels: [label.label]};
    public static function merge(labels:Array<Label>):LabelList return {labels: [for (label in labels) label.label]};
    public static function frameOf(panel:Panel):Frame return {kind: panel.tone};
}
```

`block` names the other block by its attributes class. The function maps
one block's attributes class to the other's: for `from`, the other block's
to this block's; for `to`, this block's to the other's. A function of an
array, such as `Array<Label>`, merges several selected blocks into one
(WordPress's `isMultiBlock`), and also takes one selected block. The block
that a transform makes gets the inner blocks of the block it replaces, in
order.

By hand that is a `transforms` object in each block's `registerBlockType`
settings in the editor script; `block.json` has no `transforms`:

```js
registerBlockType( 'acme/label-list', { edit, save, transforms: { from: [ {
    type: 'block', blocks: [ 'acme/label' ], isMultiBlock: true,
    transform: ( attributes, innerBlocks ) =>
        createBlock( 'acme/label-list', { labels: attributes.map( ( { label } ) => label ) }, innerBlocks.flat() ),
} ] } } );
registerBlockType( 'acme/panel', { edit, save, transforms: { to: [ {
    type: 'block', blocks: [ 'acme/frame' ],
    transform: ( attributes, innerBlocks ) => createBlock( 'acme/frame', { kind: attributes.tone }, innerBlocks ),
} ] } } );
```

Nothing checks it before the editor runs, and each mistake fails without a
word (read from the pinned Gutenberg, `switchToBlockType` and
`getPossibleBlockTransformations` in `@wordpress/blocks` 15.13.0; only the
correct forms are tested in WordPress):

- a misspelt name in `blocks` makes the switcher offer no transform, and a
  misspelt name in `createBlock` makes the transform do nothing:
  `createBlock` makes a `core/missing` block of an unknown name, and
  `switchToBlockType` drops a result that holds no block of the target's
  name;
- a misspelt attribute in the object given to `createBlock` is dropped, and
  `attributes.labels` read from one block where `isMultiBlock` gives an
  array is `undefined`;
- leaving out `innerBlocks` drops the panel's blocks, and a target whose
  edit view shows no inner blocks holds them out of sight, and its save view
  does not write them;
- for one selected block the editor takes the first transform that fits, a
  `to` transform of the source before a `from` transform of the target; for
  several, the first that merges several. A transform after one that always
  fits first is never used.

Here these are compile errors (`WPX6037`), at the transform or the value:

- `block` that names a class that no block of `WordPress.plugin` has, the
  block itself, WordPress's block (its attributes are not typed yet,
  `wordpresshx-sdk-065.6`) or another plugin's block (`ForeignBlock.named`);
- a function of another type than the attributes classes say;
- a transform from a block whose attributes include rich text: the editor
  holds rich text as a `RichTextData` value, not the `String` that the class
  declares;
- a function that returns `Null<Target>`: WordPress makes the block from the
  result;
- a transform from a block that holds inner blocks into one whose edit view
  shows none, or whose edit view locks its template with `templateLock: All`
  or `ContentOnly` (the editor makes the blocks it gets follow the template),
  unless the transform takes one block whose own edit view locks a template
  that fits the target's;
- a transform into a block with `supports: {inserter: false}` from a block
  that holds no inner blocks: the switcher never lists the target, and
  pasting into it uses only the inner blocks that a transform gives;
- a transform that the editor never uses, after one that fits first;
- `transforms` on a dynamic block (declare the transform on the other
  block);
- `transforms` that is not an object literal or is empty, a key other than
  `from` and `to` (`ungroup` is "not typed yet"), a `from` or `to` that is not
  an array literal or is empty; a transform that is not an object literal,
  sets a key twice, lacks `block` or `transform`, writes `type` (WordPressHx
  writes `type: "block"`; `raw`, `shortcode`, `prefix`, `enter` and `files`
  transforms are not typed yet), `isMultiBlock` (read from the function),
  `blocks` (one block per transform), `isMatch` or `priority`.

The checks of inner blocks, locked templates and targets that the editor
never offers run after typing, with the edit views: `wphx build` and
`wphx dev` report these; the editor's own diagnostics do not.

The editor script gets each block's transforms in its `registerBlockType`
settings: WordPressHx writes `{type: "block", blocks: [other], transform}`,
where `blocks` names the other block either way, the source of a `from`
transform and the target of a `to` transform, as WordPress reads it; with
`isMultiBlock: true` for a function of an array. The `transform` calls the
function and makes the target with `createBlock`, with the source's inner
blocks. A block without `transforms` keeps the registration it had.

Limits:

- no transform from a block with a rich-text attribute, even one the function
  does not read (`wordpresshx-sdk-065.20`);
- only `block` transforms between blocks of this plugin: no `raw`,
  `shortcode`, `prefix`, `enter`, `files` or `ungroup` transforms, no
  `isMatch` or `priority`, and no wildcard `*` source;
- no WordPress blocks until their attributes are typed
  (`wordpresshx-sdk-065.6`), and no other plugins' blocks;
- a dynamic block declares no transforms yet, but other blocks may name it;
- the function makes the target's attributes: it does not make several
  blocks or change the inner blocks, which the target gets as they are.
  Neither the editor nor WordPressHx checks that the target's
  `allowedBlocks` admits them, or that a `parent` of theirs that names the
  source names the target too;
- the switcher lists a target only where it may be inserted: a target whose
  `parent` or `ancestor` the place does not meet is not offered there, which
  WordPressHx does not check;
- in a WordPressHx plugin, the function may be any function of the right
  type. WordPressHx does not check what it does, unlike a deprecation's
  `migrate` (`WPX6123`). It runs in the editor script.

What checks it: `packages/cli/scripts/test-editor-entry.py` (the
`registerBlockType` calls of a plugin with `to`, `from` and merging
transforms against hand-written calls, a block without transforms unchanged,
no `transforms` in any `block.json`, a dynamic block named by another's
transforms, a pair whose locked templates fit, and 28 compile errors at
their positions for the mistakes above) and, in WordPress 7.0, the `supports` lane
(`scripts/scaffold/test-plugin-block-supports.py`) on static blocks, with
React's development build and a clean console: a panel with a `to`
transform to a frame, a label list with a merging `from` transform from
labels, and a label with a `from` transform from a list. The switcher of one
label, and of two labels selected together, offers Label list; choosing it
for one label gives a list of that label, and undo the label back; choosing
it for both merges them into one list of their labels in order, undo gives
the two labels back and redo the list; the list's switcher offers Label, which
gives a label of the first label, and undo gives the list back; the
warning panel's switcher offers Frame, which gives a frame of the panel's
tone that keeps its heading and paragraph; no block is offered as a
transform into itself; and the stored post, the reloaded editor and the
public page hold the frame and the list, against hand-written markup.

### Data from WordPress: loaders

Markup cannot call WordPress: reflaxe.php compiles it into public PHP, and
`wordpresshx.api` runs only in the plugin's private runtime, which stock
Haxe compiles. A dynamic block or a settings page intro that shows WordPress
data names a *loader* with `load`: a public static function of the private
runtime, outside the markup and editor packages, that may use
`wordpresshx.api`. Its result is the next parameter of the markup function,
after the attributes record (or the intro's settings object):

```haxe
Blocks.dynamicBlock(LatestRecipes, {
    title: "Latest recipes",
    category: Widgets,
    edit: LatestRecipesEditor.edit,
    load: Kitchen.newest,
    render: LatestRecipesList.render
})
```

```haxe
@:structInit final class LatestRecipes {
    public final count = 3;
}

final class Kitchen {
    public static function newest(block:LatestRecipes):Array<Post> {
        return Posts.list(Post, {perPage: block.count});
    }
}
```

```haxe
package recipe.cards.markup;

final class LatestRecipesList {
    public static function render(block:LatestRecipes, posts:Array<Post>):ServerMarkup {
        return <section class="latest-recipes">
            <h2 class="latest-recipes__title">{tr("Latest recipes")}</h2>
            <if {posts.length == 0}>
                <p class="latest-recipes__empty">{tr("No recipes yet.")}</p>
            <else>
                <ul class="latest-recipes__list"><for {post in posts}><li class="latest-recipes__item">{post.title}</li></for></ul>
            </if>
        </section>;
    }
}
```

A settings page takes `load` beside `intro`, and the intro then takes the
page's settings object and the loader's result:
`SettingsPage.of(CardSettings, {intro: SettingsIntro.render, load: Kitchen.introData})`
with `render(settings:CardSettings, data:IntroData)`.

The rules, each a compile error at `load:`, `render:` or `intro:` when it
is broken:

- A block's loader can take the attributes record first, then the block's
  declared context, then any settings classes. To read the current post in a
  Query Loop, declare `context: CardContext` with a `postId` field and use
  `load(card:Card, context:CardContext)`. Inside it,
  `Posts.find(Post, context.postId)` returns the readable post or `null`.
  A loader can leave out the context, or both records. A registered settings
  class still supplies stored settings even when used as the block context.
  Use a separate context class to read both values. An intro's loader
  takes nothing or the page's settings class. Each parameter is required
  and non-nullable.
- It returns a record (an anonymous structure, usually a typedef) whose
  fields are `String`, `Int`, `Bool` or enum abstracts over `String` or
  `Int`, an `Array` of such records, or an `Array<String>`.
  `wordpresshx.api.Post` and `Array<Post>` are such types. A nested record, an `Array` inside a record,
  `Null<T>`, a scalar on its own and `Float` are refused, as reflaxe.php
  refuses them as parameters. An `Array` of anything else, such as `Array<Int>`,
  is refused too. Put the record's `typedef` in its own file: the markup compile
  reads the whole file that holds a type it uses.
- It returns no abstract other than an enum abstract, a `PostDate`, `ValidatedUrl` ([a link](#links-in-a-loaders-result),
  which the generated adapter checks) and `RenderedContent`
  ([a post's rendered content](#the-content-of-a-post-storedcontent-and-renderedcontent),
  which the adapter filters unless WordPress rendered it in this request): not `ServerMarkup`,
  `KsesHtml`, `BlockContent`, a typedef of one, or an
  abstract over `String` of the plugin's own, also as a field of a record.
  Markup trusts `ServerMarkup` as escaped HTML and `BlockContent` as HTML that WordPress
  rendered, and stock Haxe in
  the private runtime can turn any `String` into each of them with an
  unchecked conversion. So text
  that a loader read from WordPress, such as a post title, reaches markup
  as `String`, which server HXX escapes where markup writes it.
- The markup function takes the result next, with exactly the type the
  loader returns; a render function that takes a second value that is not a
  settings class needs a `load`.

At run time the generated render adapter checks the attributes as before,
then calls the loader through a private method of the adapter class
(`loadLatestRecipes` for `recipe-cards/latest-recipes`, or
`load_recipe_cards` for the intro of the page `recipe-cards`). The method
rebuilds the private runtime's value as plain PHP, field by field and item
by item, as the REST adapter rebuilds an answer: only the declared fields are
copied, and every value must be a string, an int in Haxe's 32-bit range, a
bool, or one of an enum abstract's constants. When a value does not match,
such as a `null` that [the compiler could not see](#values-that-can-be-null),
the block renders nothing (the page prints no intro and still prints
its form), and the adapter reports it through `_doing_it_wrong()`, which
WordPress shows when `WP_DEBUG` is on. It prints no HTML comment. An
exception that a loader throws is not caught, as for hook callbacks and
route handlers. A plugin with a loader needs the private runtime, so its
blocks register only where the runtime starts (see
[Site requirements](#site-requirements-mbstring-and-utf-8)).

The plan reader rechecks each loader, the private compile checks each
loader's real signature and result against the plan, and the reflaxe.php
compile checks the markup function's parameter that takes it, so a
rewritten plan fails the build.

Checked by `scripts/test-project-api.py`: the compile errors, a block loader
and an intro loader in the recorded plans, a rewritten plan on the private
side and on the markup side (a narrower enum, a dropped loader), and the
generated adapters as goldens reviewed by hand, run against stand-ins for
the private runtime. The render adapter and loader methods
(`test/loader-adapter`) run on the host PHP and on PHP 7.4 and 8.4; the
stand-ins return a valid list, an empty one, `null`, a plain PHP array, a
`null` item, an `Int` outside 32 bits, a numeric string, a missing field,
and statuses outside the enum or with markup; every mismatch renders `""` and
reports once, and attributes that do not match skip the loader. The settings
page with an intro loader (`test/settings-adapter`) checks the capability
before it calls the loader, passes the intro the rebuilt list, and on a
mismatch prints no intro, still prints the form, and reports once.
`scripts/examples/test-first-vertical-build.py` rewrites the latest recipes
block's loader in the plan (refused by the plan reader) and gives its render
function a recipe's name typed `ServerMarkup` in the reflaxe.php compile only
(refused there). In WordPress 7.0, the first-vertical example's
`recipe-cards/latest-recipes` block lists the newest published recipes on
public pages for a visitor, a subscriber, an author with a draft and an
administrator, with a password-protected recipe's name as core REST lists
it, never a draft, pending, scheduled, private or trashed recipe, a blog post or
a page, with a `<script>` name escaped as text, and in the editor and in German
(`scripts/examples/test-first-vertical.py`). An intro loader that lists the
post meta of drafts is checked in WordPress 7.0 by
`scripts/scaffold/test-plugin-content.py`.

A block or intro has one loader. Its results are uncached. The render
function alone receives inner blocks. Loader results can carry rich HTML
only as a post's content (`KsesHtml`). Other rich HTML would need run-time
checks in the adapter.

#### Links in a loader's result

`href` and `src` in server HXX take a `ValidatedUrl`, not a `String`. A loader's record can
hold one. Give it the `String` that you have, such as a post's `link`:

```haxe
package recipe.cards;

import wordpress.hx.output.ValidatedUrl;

typedef RecipeLink = {
    final title:String;
    final link:ValidatedUrl;
}
```

```haxe
public static function newest(block:LatestRecipes):Array<RecipeLink> {
    return [for (post in Posts.list(Post, {perPage: block.count})) {title: post.title, link: post.link}];
}
```

```haxe
public static function render(block:LatestRecipes, recipes:Array<RecipeLink>):ServerMarkup {
    return <ul><for {recipe in recipes}><li><a href={recipe.link}>{recipe.title}</a></li></for></ul>;
}
```

The link may come from anywhere: a plugin can filter `post.link`, and an author can type a block
attribute. So the generated adapter checks each one, with [the rule of a theme's links](#classic-themes-wordpresstheme),
before markup gets it. The rule keeps:

- `http://` and `https://` URLs;
- a path of the site, such as `/recipes/`, a query, such as `?paged=2`, a fragment, such as `#steps`, and a PHP file, such
  as `index.php?p=3`;
- `mailto:`, `tel:` and `sms:` URLs, but only for `href`. In `src`, `action` and `formaction` markup writes `""` for them,
  without a report.

Spaces, tabs and line breaks before and after a link are taken away, so a text that an author typed with a line break after it
still works. A space inside a link is written as `%20`.

For a fragment, query or relative PHP link, write a colon as `%3A`, as in `#part%3Aone` or `?at=10%3A30`.
WordPress discards `#part:one` and `?at=10:30`. For a literal, `WPXHXX2021` points to the source
and names the byte position of the colon. A loader reports the refused link and gives the markup an empty string. WordPress keeps the link
when `/?` comes before the first colon, as in `index.php/?at=10:30`. A path such as `/posts/10:30` also works.

Every other text becomes `""`:

- `javascript:`, `data:` and all other URLs with a scheme;
- `//host/path`, which leads to another site, and each spelling that a browser or `esc_url` would turn into one,
  such as `/\host` or `/&#47;host`;
- another relative URL, such as `recipes/`, and a host without `https://`, such as `example.org/recipes`. `esc_url` would
  write `http://` before both, so write `/recipes/` or `https://example.org/recipes`;
- a URL with a tab or a line break in it, or an `http(s)` URL with a space in its host;
- a URL with `"`, `<`, `>`, `{`, `}`, `^`, a backslash or a backquote, such as `/{x}`: `esc_url` would delete the character. Write
  it encoded, such as `/%7Bx%7D`; `'` is allowed;
- a URL with an encoded line break, `%0A` or `%0D`, also in the text of a `mailto:` URL;
- a URL of more than 8,192 bytes.

The rest of the block stays: the page then has `<a href="">Soup</a>`, a link to the page itself. WordPress's
`_doing_it_wrong()` reports it, which you see with `WP_DEBUG` on:

> Recipe Cards (recipe-cards): the loader gave a text that is not an allowed link for the field link of block
> recipe-cards/latest-recipes; the link is empty.

A request reports each field of a block or page once. The report does not hold the text, because a visitor may
have written it. A `""` from your loader means "no link", so nothing reports it.

Markup prints an `<a href="">` or `<img src="">` for a `""`. When a row can be without a link, say so in the record, and
print the element only when there is one:

```haxe
typedef Source = {final title:String; final hasLink:Bool; final link:ValidatedUrl;}

// the loader
{title: row.title, hasLink: row.url != "", link: row.url}

// the markup
<li><if {source.hasLink}><a href={source.link}>{source.title}</a><else>{source.title}</if></li>
```

When a row is of no use without its link, leave it out in the loader: `[for (row in rows) if (row.url != "") {...}]`.

The rule does not say that a link leads to a site that you trust: `https://` URLs of any host pass. This matters most in
a form. `action` and `formaction` take a `ValidatedUrl` too, and the browser then sends what a visitor types to
that address. So do not give them a link that an author, a visitor or another plugin can change.

Three limits. An `Array<ValidatedUrl>` can be a loader's result, but `<for>` reads lists of records, so put the link
in a record. A route's answer holds a link as `String` (`WPHX7041`). And a `String` becomes a `ValidatedUrl` only
outside the markup package; inside it, that is a compile error, because nothing there would check it.

`scripts/scaffold/plugin-content-reads.py` shows 26 links from a block attribute in WordPress 7.0, among them
these attacks, with the report of each refused one, and a permalink that another plugin changed to `//other.test/x`. With the check taken out
of the built plugin, that link reaches the page.

### Values that can be null

Many reads give `Null<T>`: `Posts.find`, `Posts.renderedContent`, `Terms.forPost`,
`Std.parseInt`, a `Map`. Haxe itself lets such a value stand where a `T` is asked for,
and a null would then reach WordPress: one in one record of a loader left the
whole block empty, for every visitor, and one in a route's answer gave a 500. So
`wphx` compiles the code in the source roots of the project with Haxe's
[null safety](https://haxe.org/manual/cr-null-safety.html), and the place is a compile error:

```text
src/recipe/box/Items.hx:11:10: wphx WPHX2002 [haxe-typing-and-plan]: Null safety: Cannot access "title" of a nullable value.
  fix: The value before the dot can be null, as `Posts.find` gives for a post that is not there. Test it first, such as `if (value == null) return ...;`, or say what to use then: `value?.field ?? other`.
```

VS Code shows the same error and fix at the same place when you save the file
([Editor setup](#editor-setup)). In a project from an older `wphx`, run `wphx build` or `wphx dev` once first.

The same holds for a value that goes into a text, with `+`, `+=` or `'$value'`. Haxe itself
would write the word `null` there:

```haxe
"On " + form.when                // an error: form.when can be null
"On " + (form.when ?? "no date") // the parentheses are needed: + comes before ??
'On ${form.when ?? "no date"}'
```

`wphx` adds this rule to Haxe's check, which has none for it. It follows the same tests for null, and
its error reads `Cannot pass nullable value to not-nullable argument "value" of function "addToText"`:
to get Haxe's answer, `wphx` gives it a copy of the function in which the value is passed to
such a function. The copy is in no build. A few values, such as a `Null<Int>` after
`+=`, get a second error from Haxe itself at the same place. `wphx` does the same for `items.map(...)` and
`items.filter(...)`, whose code Haxe inlines and then misses a null list there. That error, as that of a loop over
the list, reads `Cannot access "length" of a nullable value`; a list in a local, or in a loop, has a second one,
`Cannot perform array access on nullable value`. Write `(items ?? []).map(...)`, or test `items` first.

```haxe
final recipe = Posts.find(Recipe, id);
if (recipe == null) {
    return null; // a route then answers 404
}
return {
    title: recipe.title,
    content: Posts.renderedContent(recipe) ?? Posts.noContent()   // null for a password that was not given
};
```

The rule is the same for every type and every function of the code in the source roots, not only
for loaders, and in the editor package too (see below). A project's tests are not checked, since a null
fails there by itself (`wphx test` checks no code for nulls). The compiler of the markup package has checks
of its own.

**What passes without a word.** Haxe follows a test for null, `if (value == null) return`, a
`value != null && ...`, `??` and `?.`, for a local variable, a parameter, a field of an object, and an optional
field of a record (`if (form.note != null) use(form.note)`). An optional parameter
(`?format:String`) and an optional record field (`final ?note:String`) are `Null<...>`. A loop over a
`Map`, a class whose constructor sets each field, a static `var` that a hook callback fills
(`static var latest:Null<String> = null;`), and a local variable that each branch sets need nothing.

**Correct code that Haxe refuses.** Haxe does not follow every test:

| Refused | Write |
| --- | --- |
| `case null: ""; case text: text;` | `if (text == null) return "";` before the `switch`, or `text ?? ""` |
| `a + b` of two texts, after `if (a == null \|\| b == null) return "";` | `'$a$b'` |
| `map.exists(key) ? map[key] : 0` | `map[key] ?? 0` |
| `final found = post != null;` and then `found ? post.title : ""` | the test itself: `post != null ? post.title : ""` |
| `posts.filter(post -> post != null)`, still an array of `Null<...>` | `[for (post in posts) if (post != null) post]` |
| `while (names.length > 0) use(names.pop());` | `final name = names.pop(); if (name == null) break;` in the loop |
| `static var counter:Int;` | `static var counter = 0;` |
| a constructor that calls a method and then sets a field | set every field first |
| `rows.push({label: label})`, after `if (label != null)` | `rows.push({label: (label : String)})` |

`@:nullSafety(Off)` before a function or a class turns the check off there. It hides every
null in it, also one that you did not think of, so keep it to one small function:

```haxe
/** The table has a row for each status. */
@:nullSafety(Off) static function label(status:PostStatus):String {
    return labels[status];
}
```

**In the editor package.** `wphx` compiles that code apart, to JavaScript, with the same check and the same
fixes, so a helper moves from the editor to the server without new errors. State and refs that start as null,
entity data that has not loaded, and `props.className` are `Null<...>` there.

React shows nothing for a null, so a null is fine as a child and as the result of a component that returns
`ReactNode`:

```haxe
static function Note(props:{final ?text:String;}):ReactNode {
    if (props.text == null) return null;
    return <p>{props.text}</p>;
}
// in a view:
<Panel.Note text={note.value}/>             // an optional prop of your own component takes a null
<p>{note.value}</p>                         // empty while it is null
<if {title != null}>{title.length}</if>     // <if> is a test that Haxe follows
<if {post.value != null}>{post.value.name}</if>   // also of a state's value
<for {item in posts.value ?? []}><li key={item.id}>{item.name}</li></for>   // no items until they have loaded
```

| Refused in the editor | Write |
| --- | --- |
| `<p id={title}>`, `<Button className={title}>`: a prop of an HTML element or a WordPress component | `className={title ?? ""}`, or `<if {title != null}>` around the element |
| `<if {props.active}>` with an optional `?active:Bool` | `<if {props.active == true}>` |
| `<for {item in props.items}>` with an optional `?items`, or a state that starts as null | `<for {item in props.items ?? []}>`, or `<if {props.items != null}>` around it |
| a required prop of your own component, `<Panel.Badge label={title}/>` | `label={title ?? ""}`, or declare it `final label:Null<String>` |
| `return null` in a function that returns `BrowserNode`, which is one element | return `ReactNode`; in an edit or save view, `return <></>` |

**Nulls without an error.** Some nulls pass the check, and then the block is empty and
the adapter reports it when `WP_DEBUG` is on, the null goes into a text, or the browser's console has the error:

- **A text made by a function.** `Std.string(value)`, `names.join(", ")`, `buffer.add(value)` and
  `trace(value)` write the word `null` for a null.
- **A text of several hundred parts** in one expression, or a function with a chain of some two hundred `else if`: this
  is too deep for the check of texts, which leaves the function out. Haxe's own check still reads it.
- **A text in the markup package.** Only the initial values of its fields are checked: the
  functions there compile apart, with checks of their own.
- `items.map(...)` and `items.filter(...)` of a null list in a constructor or in the initial value of a field.
- An item after the end of an array, such as `posts[9]`.
- `Sys.getEnv("NAME")` and `haxe.Json.parse(text)`, whose types do not say `Null`, and a
  value from PHP or JavaScript through an extern of your own that does not say it.
- In the editor, functions and fields of the browser, such as `document.getElementById("id")`, `querySelector(...)`,
  `closest(...)`, `parentElement`, `getAttribute("name")` and `localStorage.getItem("key")`:
  Haxe's types of the browser do not say that they can give null. Write the type yourself:
  `final stored:Null<String> = js.Browser.window.localStorage.getItem("key");`.

Checked by `packages/cli/scripts/test-diagnostic-positions.py` (the errors, their fixes, and that the code of
this section compiles), `packages/cli/scripts/test-display-requests.py` (the same errors in the editor, also beside code that
is being written) and `packages/cli/scripts/test-warm-server.py` (the same errors in `wphx dev`). `packages/cli/scripts/test-warm-editor.py` checks that
a compile server gives the errors of the editor package again, and that they go after the fix.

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
3. writes the classes to `includes/markup/`, lists them in
   `includes/autoload.php`, which loads each one when a request first uses it,
   and generates an adapter method that type-checks the hook's arguments and
   returns the markup class's already-escaped string:

```php
public static function decorate($title = null, $postId = null) {
	if ( \is_string( $title ) && ( \is_int( $postId ) || ( \is_string( $postId ) && (string) (int) $postId === $postId ) ) && (int) $postId >= -2147483648 && (int) $postId <= 2147483647 ) {
		return \Typed\News\Markup\Hx_5_typed_4_news_6_markup_10_TitleBadge::decorate( $title, (int) $postId );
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
planned parameters, or the build fails as [`WPHX7005`](#wphx7005) at that method. Neither an
`#if` that gives a callback another return type in the reflaxe.php compile nor
a rewritten plan can wire the adapter to a function that returns a plain
`String`. In that compile the project's source root has the lowest class-path
priority, and a project module in `wordpress.hx.*`, `reflaxe.*`, or `tink.*`
fails as `WPHX3602`, so a project cannot replace the SDK's escaping code or the
compiler. The guarantee covers code reflaxe.php compiles; compiler macros that
the project itself adds (`--macro`, `@:build`) are outside it, as ADR-012 says.

The markup package compiles only through reflaxe.php; nothing falls back to
stock Haxe. Ordinary helper code compiles, in the package and in the classes it
calls: `++` and `+=`, an `if` without `else`, comparisons and conditional
values, numbers in text, `switch`, and parameters with a constant default. So
do loops: `for (index in 0...count)`, `for (name in names)` over a list of
strings or records, `while` (also `while (count-- > 0)`) and `do`-`while`, and
`[for (index in 0...count) text].join(", ")`. A local may get its value later,
in each branch of an `if`. A method may return `Void`, `Int`, `Bool`, `String`,
`Null<String>`, `Array<String>`, `Array<Int>`, a record or a list of records, and take any number of
parameters of the same types except `Void`, in any order. A local may hold each of these too. A call may
also be a statement, of a `Void` method or of one whose result is not used. For
example, this helper

```haxe
public static function stars(rating:Int, most:Int = 5):String {
	var text = "";
	for (index in 0...most) {
		text += index < rating ? "★" : "☆";
	}
	return 'Rated $text ($rating of $most)';
}
```

becomes this PHP:

```php
public static function stars(int $rating, int $most = 5): string {
	$text = '';
	for ( $index = 0; $index < $most; ++$index ) {
		$text .= $index < $rating ? '★' : '☆';
	}
	return 'Rated ' . $text . ' (' . $rating . ' of ' . $most . ')';
}
```

and this one

```haxe
public static function menu(dishes:Array<Dish>):String {
	var text = "";
	for (dish in dishes) {
		if (dish.open) {
			text += dish.title + ". ";
		}
	}
	return text;
}
```

becomes a `foreach`:

```php
public static function menu(array $dishes): string {
	$text = '';
	foreach ( $dishes as $dish ) {
		if ( $dish['open'] ) {
			$text .= $dish['title'] . '. ';
		}
	}
	return $text;
}
```

A helper may also make a list and return it, for `<for {name in filled(names)}>`
or for another helper:

```haxe
public static function filled(names:Array<String>):Array<String> {
	final kept:Array<String> = [];
	for (name in names) {
		if (name != "") {
			kept.push(name);
		}
	}
	return kept;
}
```

```php
/**
 * Takes each list of strings as an array.
 *
 * @param array<int, string> $names Read-only list of strings.
 * @return array<int, string> The list.
 */
public static function filled(array $names): array {
	$kept = array();
	foreach ( $names as $name ) {
		if ( '' !== $name ) {
			$kept[] = $name;
		}
	}
	return $kept;
}
```

A method changes only a list that it made, before another name has it. In Haxe
two names can share one list, and PHP gives each its own copy, so a change of a
shared list would do something else in PHP. Such a change, also of a list that
the method takes as a parameter, is an error at that line. Change a copy
instead: `final own = names.copy();`.

Helpers can use the everyday functions of Haxe's standard library. This one
shortens a list for a line of text:

```haxe
static function some(names:Array<String>):String {
	final filled = names.filter(name -> name != "");
	final more = filled.length - 3;
	return filled.slice(0, 3).join(", ") + (more > 0 ? ' and $more more' : "");
}
```

```php
public static function some(array $names): string {
	$filled = \array_values( \array_filter( $names, static function (string $name): bool {
		return '' !== $name;
	} ) );
	$more = \ReflaxePhpInt32Runtime::subtract( \count( $filled ), 3 );
	return \implode( ', ', \array_slice( $filled, 0, 3 ) ) . ( $more > 0 ? ' and ' . $more . ' more' : '' );
}
```

| For | These compile |
| --- | --- |
| Lists | `names[0]`, `contains`, `indexOf`, `concat`, `slice`, `map`, `filter`, `reverse`, `sort`, `haxe.ds.ArraySort.sort` |
| Text | `toUpperCase`, `toLowerCase`, `charAt`, `indexOf`, `substr`, `substring`, `split`; `StringTools.contains`, `startsWith`, `endsWith`, `trim`, `ltrim`, `rtrim`, `replace`, `lpad` |
| Numbers | `Std.parseInt(text) ?? 0`, `Std.int(a / b)`, `a % b`, `Math.floor`, `ceil` and `round` of `a / b`, `Std.int(Math.max(a, b))` and `min`, `&`, `\|`, `^`, `~`, `<<`, `>>`, `>>>` |

They give the same result as Haxe, also for a text such as `"Größe"` or a
negative position. Four rules follow from that:

- **An element that may not be there needs a value for that case.** Outside a
  list, Haxe gives null. Write `names[0] ?? "nobody"`, or check first:
  `if (names.length == 0) return "";` lets the rest of the method read
  `names[0]`. In `for (index in 0...names.length)`, `names[index]` compiles as
  it is.
- **A number that may be 0 cannot divide.** Check it first, such as
  `total > 0 ? Math.round(part * 100 / total) : 0`.
- **`sort` needs a function literal that compares the same value of both
  elements**, such as `(a, b) -> a < b ? -1 : a > b ? 1 : 0`. Haxe's
  `names.sort` leaves elements that compare as equal in no certain order. To
  sort records, or texts by their length, write
  `ArraySort.sort(cards, (a, b) -> a.minutes - b.minutes)`, which keeps them in
  the order they had. Both change the list, so the rule about lists above
  applies: sort a copy.
- **`map` and `filter` take a function literal that gives one value**, such as
  `names.map(name -> label(name))`, not `names.map(label)`. For more code, use
  a `for` loop.

Code that reflaxe.php does not compile yet fails as `WPHX2002` at
its position. Among it are `==` between two lists, an
optional parameter without a default (`?note:String`), a loop that numbers its
elements (`for (index => name in names)`), a loop that changes its own list, a
local that hides another one in the same function, `Float` values, and the functions that the table does not name, such as `insert` and `lastIndexOf`;
the full list is in the
[reflaxe.php README](../../compiler/reflaxe.php/README.md). Stock Haxe code (other hook callbacks, route handlers, and their
helpers) may not use the markup package: a call, a reference, a subclass, or a
static initializer that uses it also fails as [`WPHX7701`](#wphx7701) at that position, and
markup-package classes are excluded from stock output, which is also checked
to contain none (`WPHX5200`). A callback in the package must return `ServerMarkup`, a callback outside
it may not, a REST handler may not live in it, and no hook callback may take a
`ServerMarkup` parameter, because WordPress and other plugins can pass any
string to a hook. The generated classes pass the same PHP quality gate as the
other public files, with two exceptions (`tooling/php-quality/toolchain.json`):
their compiler-derived `Hx_<length>_<segment>` class names, and findings about
what the author wrote in Haxe, such as an unused parameter, a parameter named
`list`, a condition that is always true, or code after a `return`. Those are valid Haxe that PHP runs
the same way, so they do not stop the build.

The markup compile runs the SDK exposed next to the CLI as `browser-sdk`,
from its `packages/hxx` directory with the Lix Haxe shim, so `lix download`
must have run there for the pinned `tink_hxx` closure
(`packages/hxx/dependency-lock.json`). It also needs reflaxe 4.0.0-beta,
installed with the `haxelib` next to that Lix shim, as the server HXX gates
use it. A project without a markup package needs neither. The
[build command](#build-wphx-from-this-checkout) sets all of this up.

Limits: among the reviewed hooks only `the_title` filters a `String`; the only
admin markup is the body of an admin page (see [Admin pages](#admin-pages)), a
settings page intro (see
[Settings page intro](#settings-page-intro)) and an admin notice's message (see
[Admin notices](#admin-notices)), and a dynamic block's render
function also returns `ServerMarkup` (see [Dynamic blocks](#dynamic-blocks));
reflaxe.php admits a read-only record (a
`typedef` of `final` `String`, `Int`, and `Bool` fields, or a `final`
`@:structInit` class of `public final` ones) as a markup
function parameter, with a PHPDoc array shape that passes that gate. A
settings class reaches a render function or an intro that way (see
[Settings pages](#settings-pages)), and so do a dynamic block's attributes
(see [Dynamic blocks](#dynamic-blocks)). A field of such a record or
record class may also be an abstract over `String` that declares no
members, such as `ValidatedUrl` or `BlockContent`: it is a `string` in the
shape, and server HXX writes it by its own type, so `{post.link}` in
`href` goes through `esc_url` and `{post.content}` is written as it is
(`fixtures/server-hxx`: `TodoCard.linked` and `linkedList` for records,
`linkedCard` for a record class). A [loader's result](#links-in-a-loaders-result) may hold a
`ValidatedUrl`; settings and attributes hold no such field.
`scripts/scaffold/test-plugin-markup.py` checks
byte-identical builds, the hand-reviewed goldens in `test/plugin-markup`, the
compile-negative cases (unsupported markup code, stock code that uses the
package, a callback signature that differs between the two compiles, and a
module in an SDK package), rewritten plans, a plugin with stock and markup
callbacks, and two such plugins together on WordPress 7.0.

### Settings pages

A settings page under the WordPress Settings menu is one class whose fields
are its settings. Each field's initializer is its default, `@:label` names
it on the page, and everything WordPress needs is derived:

```haxe
package greeting.settings;

@:structInit final class GreetingSettings {
    @:label("Greeting text") public final text = "Hello";
    @:label("Shout the greeting") public final shout = true;
}
```

```haxe
WordPress.plugin({
    settings: [
        SettingsPage.of(GreetingSettings, {
            title: "Greeting settings",
            sanitize: {text: Greeting.cleanText},
            intro: GreetingPage.intro
        })
    ]
})
```

What wphx derives:

| Value | Rule | For `GreetingSettings` in `greeting-settings` |
| --- | --- | --- |
| Option name | The option prefix (the plugin slug with underscores, then `_`), then the field in snake case: each capital becomes `_` and its lowercase letter | `greeting_settings_text`, `greeting_settings_shout` |
| Field kind | `String` gives a text input, `Bool` a checkbox | text, checkbox |
| Default | The initializer, a literal or an inline constant; passed to `register_setting` and to every `get_option` | `"Hello"`, `true` |
| Label | `@:label("...")`, or the field name in words | "Greeting text", "Shout the greeting" |
| Page slug and settings group | The plugin slug for the first page listed; for a later page, the plugin slug, `-`, and the class name without a final `Settings` in lowercase words joined by hyphens | `greeting-settings` |
| Title and menu entry | `title`, or the plugin name | "Greeting settings" |
| Capability | `manage_options` | `manage_options` |

The title, the menu entry, each label and the settings error are in the
site's language when a translation of the plugin has them, with the plugin
slug as the text domain
([Translations](#translations-tr-and-trn)).

The page's options object is optional; its fields are `title`, `sanitize`,
`intro` and `load`.

- **`sanitize`** maps fields to public static methods `(value:T) -> T`, with
  `T` the field's type. WordPress calls the method before it stores a value
  of that type; it can call it more than once for one save, so applying it
  to its own result must give the same value. A field without one stores the
  submitted value as it is: the text that `options.php` trimmed, or the
  checkbox's state. That is also what WordPress stores for a registered
  setting without a sanitize callback; every place that WordPressHx prints a
  setting escapes it. Either way every setting is registered with the
  adapter's `sanitize_<option>` callback, which checks the type first: a value
  of another type (a form can submit `text[]=x`) keeps the stored value and
  reports a settings error.
- **`intro`** names server HXX that the page prints between its heading and
  its form (next section).
- **`@:option("greeting_settings_greeting")`** on a field names its option
  instead. Renaming a field renames its option, which starts empty; name the
  old option to keep stored values.

The settings class is a `final` `@:structInit` class, alone in its module,
outside the markup and editor packages, with only `public final` `String` and
`Bool` fields that have constant initializers. `@:structInit` gives it the
constructor that the generated adapter calls, and lets a test build one with
an object literal, where left-out fields keep their defaults:
`Kitchen.footerOf({footer: "Fresh"})`.

The stock typing compile fails at the class, the field, or the `SettingsPage.of`
call for:

- unknown metadata on a field (such as `@:lable`; [`WPHX7312`](#wphx7312)),
  metadata given twice ([`WPHX7313`](#wphx7313)), or metadata that is not one
  literal string ([`WPHX7008`](#wphx7008));
- a field without an initializer ([`WPHX7057`](#wphx7057)), an initializer
  that is not a constant ([`WPHX7058`](#wphx7058)), a type other than
  `String` or `Bool` (also `Null<String>`; [`WPHX7056`](#wphx7056)), a field
  that is not `public final` ([`WPHX7055`](#wphx7055)), a method or a static
  member ([`WPHX7053`](#wphx7053)), or a constructor of its own
  ([`WPHX7311`](#wphx7311));
- a class that is not `@:structInit` or not final, or is an interface
  ([`WPHX7051`](#wphx7051)), is generic or extends or implements another type
  ([`WPHX7052`](#wphx7052)), has `@:native` ([`WPHX7028`](#wphx7028)), has no
  fields ([`WPHX7054`](#wphx7054)), is not the main class of its module
  ([`WPHX7029`](#wphx7029)) or shares it ([`WPHX7310`](#wphx7310)), or is in
  the markup or editor package ([`WPHX7020`](#wphx7020),
  [`WPHX7021`](#wphx7021)); and a `SettingsPage.of` given something other
  than a class ([`WPHX7050`](#wphx7050));
- a text default outside printable ASCII, such as one with a line break
  ([`WPHX7315`](#wphx7315); the plan receipt that wphx publishes beside the
  plugin is printable-ASCII JSON);
- a field name with a digit or two capitals in a row, or that does not start
  with a lowercase letter ([`WPHX7314`](#wphx7314); for `showURL` the fix
  says to rename it to `showUrl`), or an option name over WordPress's 191
  characters or an `@:option` without the plugin's prefix
  ([`WPHX7316`](#wphx7316); the fix names an option that keeps the rules);
- an option that WordPress itself uses ([`WPHX7317`](#wphx7317)), derived or
  named with `@:option`, in any case: one that the WordPress 7.0 source names literally in an option
  function or `populate_options()` (`CoreOptions.hx`, 256 names generated
  from the pinned image; plugin `page` with the field `onFront` would store
  `page_on_front`, and plugin `ftp` with the field `credentials` core's
  `ftp_credentials`), `recovery_keys`, which core reads through a property,
  one that starts with `widget_` or `theme_mods_`, or one that ends in
  `_children` (a taxonomy's hierarchy) or `user_roles`, where WordPress keeps
  the roles after the site's table prefix (plugin `wp` with
  `@:option("wp_user_roles")`). Saving the page would overwrite such an
  option, and deleting the plugin would delete it. A name that core builds
  another way is not covered. When the plugin's option prefix itself starts
  with `widget_` or `theme_mods_`, no option can avoid it, and the error is
  [`WPHX7304`](#wphx7304), whose fix names another `projectId`;
- two fields, in one class or two, that store one option
  ([`WPHX7318`](#wphx7318));
- a class listed twice ([`WPHX7301`](#wphx7301)), two classes that give one
  page slug ([`WPHX7305`](#wphx7305); one class name in two packages), a later
  class named only `Settings` ([`WPHX7302`](#wphx7302)) or whose name gives a
  slug with `_` ([`WPHX7303`](#wphx7303)), a first page whose slug, the plugin
  slug, is a WordPress settings group ([`WPHX7304`](#wphx7304)), or two pages
  with one title ([`WPHX7307`](#wphx7307));
- `settings` that is not an array literal ([`WPHX7023`](#wphx7023)), an entry
  that is not one `SettingsPage.of` call ([`WPHX7024`](#wphx7024)), or a
  `SettingsPage.of` outside it ([`WPHX7025`](#wphx7025));
- an unknown option ([`WPHX7007`](#wphx7007)), an option given twice
  ([`WPHX7006`](#wphx7006)), options or a `sanitize` that are not an object
  literal ([`WPHX7012`](#wphx7012), [`WPHX7319`](#wphx7319)), a `sanitize`
  entry for a field the class does not have ([`WPHX7320`](#wphx7320)), or a
  sanitize method whose parameter or return type is not its field's
  ([`WPHX7036`](#wphx7036), [`WPHX7322`](#wphx7322)), is nullable
  ([`WPHX7039`](#wphx7039)), is in the markup package
  ([`WPHX7020`](#wphx7020)), or that takes no parameter or more than one
  ([`WPHX7321`](#wphx7321), [`WPHX7033`](#wphx7033));
- a page title or label that WordPress would print as HTML
  ([`WPHX7308`](#wphx7308); the fix gives plain text to use instead), or no
  `title` when the plugin name cannot be one ([`WPHX7306`](#wphx7306)).

The plugin plan records each page's class, and for each setting its field,
option, kind and default, and its sanitize method. The plan reader checks a
rewritten plan again: the slug the class and position give, the option the
field gives (unless `@:option` named it), no core option, one page per class,
a printable-ASCII default of the setting's kind, and the sanitize signature.
Every plugin build then runs a plan check: a compile without output of the
project's entry point (`entryPoint` in `wordpress-hx.json`, never a path from
the plan), where `WordPress.plugin` compares what it derives with the plan,
page by page and field by field. The adapter builds settings objects from the
plan's fields in order, registers the plan's defaults, and calls the plan's
sanitize methods, so a plan rewritten to swap two fields, change a default or
a kind, drop or replace a sanitize method, or remove a page fails at the field,
the `sanitize` entry, or the page ([`WPHX7005`](#wphx7005)). So `WordPress.plugin` must be
declared in the entry point class, the plan must name that file, and the
check fails when the entry point declares no plugin. The check catches plan
drift: a stale, edited, or rewritten plan file, or a plan writer that
disagrees with the source. It does not stop a hostile project macro: project
macros run arbitrary code in every compile, so one written to hide a rewrite
could do so in both. A plugin whose only
Haxe-owned behavior is a settings page builds too; its private runtime is
then only the Haxe PHP runtime.

### Settings page intro

`intro` names a public static function of the markup package that takes the
page's settings class and returns `ServerMarkup`:

```haxe
package greeting.settings.markup;

// ServerMarkup comes from markup/import.hx, GreetingSettings from the parent package.
final class GreetingPage {
    public static function intro(settings:GreetingSettings):ServerMarkup {
        return <section class="greeting-intro" data-greeting={settings.text}>
            <p>Visitors see this greeting: <strong>{settings.text}</strong></p>
            <if {settings.shout}><p>It is shouted.</p></if>
        </section>;
    }
}
```

The generated page method keeps the capability check and the native Settings
API form, and prints the intro's markup between the heading and the form:

```php
public static function render_greeting_settings(): void {
	if ( ! \current_user_can( 'manage_options' ) ) {
		return;
	}
	echo '<div class="wrap"><h1>' . \esc_html( \get_admin_page_title() ) . '</h1>';
	$settings = array(
		'text'  => self::setting_greeting_settings_text(),
		'shout' => self::setting_greeting_settings_shout(),
	);
	/* phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- server HXX escaped every value in this markup */
	echo \Greeting\Settings\Markup\Hx_8_greeting_8_settings_6_markup_12_GreetingPage::intro( $settings );
	echo '<form action="options.php" method="post">';
	\settings_fields( 'greeting-settings' );
	\do_settings_sections( 'greeting-settings' );
	\submit_button();
	echo '</form></div>';
}
```

The form stays native because WordPress owns saving it: `settings_fields()`
writes the settings group and the nonce that `options.php` checks, and
`options.php` checks the capability and runs each value through the
setting's sanitize callback. The intro sits outside the `<form>` element, so
nothing it prints is submitted with the form. The intro receives the settings
as a record, a PHP array that reflaxe.php reads as `$settings['text']`, with
each value as its field shows it (next section). Server HXX escaped every
value in the intro's markup, so the page prints it as is. The WordPress
coding standard's escaping sniff cannot see that the markup class returns
escaped HTML, so the CLI writes one fixed `phpcs:ignore` for that sniff on
the line before that statement; it is the only escaping exception in the
generated public PHP (`server-hxx-settings-intro` in
`tooling/php-quality/toolchain.json`).

The stock typing compile fails at the `intro:` value when the function is not
in the markup package ([`WPHX7037`](#wphx7037)), does not return exactly
`ServerMarkup` (a `Null<ServerMarkup>` does not; [`WPHX7059`](#wphx7059)), or
does not take exactly the page's settings class ([`WPHX7323`](#wphx7323)).
The plan reader rechecks a rewritten plan, and the reflaxe.php compile
of the markup package checks the function again, so an `#if` that makes it
return a `String` there fails as [`WPHX7005`](#wphx7005) at the function. Limits: the
intro is the only server HXX on the page; the fields still render through the
Settings API.

With `load` beside `intro`, the intro also takes the result of a loader, a
function of the private runtime that may read WordPress, after the settings
object: `SettingsPage.of(GreetingSettings, {intro: GreetingPage.intro, load: Greeting.recent})`
with `intro(settings:GreetingSettings, recent:Array<Post>)`. The loader takes
nothing or the page's settings class. A page with `load` but no `intro` is a
compile error ([`WPHX7309`](#wphx7309)). When its result does not match its
declared type, the page prints no intro, still prints its form, and reports
it through `_doing_it_wrong()`. See
[Data from WordPress: loaders](#data-from-wordpress-loaders).

### Settings in hooks, routes, and render functions

A hook callback, a REST route handler, or a dynamic block's render function
reads settings through a parameter of a settings class, after the values
WordPress passes to it: the leading hook arguments the callback takes (an
action may take only settings), a route's path values, or a block's
attributes record. A misspelled field is Haxe's own error where it is read, with
completion in the IDE:

```haxe
// WordPress passes the title; the settings object follows it.
public static function shoutTitle(title:String, settings:GreetingSettings):String {
    return settings.shout ? title + "!" : title;
}

// The route has no path values.
public static function current(settings:GreetingSettings):GreetingReply {
    return {text: settings.text, shout: settings.shout};
}

// An action may take only settings, of more than one page.
public static function noteSettings(greeting:GreetingSettings, signature:SignatureSettings):Void {}

// In the markup package: the block's attribute `name`, then the settings.
public static function render(name:String, settings:GreetingSettings):ServerMarkup {
    return <p class="greeting-block" data-name={name}>{settings.text}, {name}<if {settings.shout}>!</if></p>;
}
```

Each setting gets one private generated method in `includes/PrivateBridge.php`.
It is the only code that reads the option back; the field, the sanitize
fallback, and every settings object go through it:

```php
private static function setting_greeting_settings_text(): string {
	$value = \get_option( 'greeting_settings_text', 'Hello' );
	return \is_string( $value ) ? $value : 'Hello';
}

private static function setting_greeting_settings_shout(): bool {
	$value = \get_option( 'greeting_settings_shout', true );
	return false !== $value && '' !== $value && '0' !== $value;
}

public static function shoutTitle($title = null) {
	if ( \is_string( $title ) ) {
		return (string) \<private runtime>\greeting\settings\Greeting::shoutTitle( $title, new \<private runtime>\greeting\settings\GreetingSettings( self::setting_greeting_settings_text(), self::setting_greeting_settings_shout() ) );
	}
	...
}
```

Code that stock Haxe compiled (hook callbacks outside the markup package and
route handlers) gets an instance of the settings class, built with the
constructor `@:structInit` gives it; the readers never pass it null.
Markup-package code, which reflaxe.php compiled, gets a record: the render
adapter passes `array( 'text' => self::setting_greeting_settings_text(),
'shout' => self::setting_greeting_settings_shout() )` after the attributes.
The two lanes never pass a settings value to each other: each adapter builds
the value for the one function it calls.

Why the rule: WordPress returns whatever is stored, and any code can store any
value with `update_option` (or a database import can), but the typed Haxe
methods and the reflaxe.php classes accept only their exact types. So a value
is read as its form field shows it. A text reads a stored string. A checkbox
reads true for the two ways WordPress stores a checked box, `true` (in the
request that saved it) and `"1"` (read back), and false for an unchecked one,
`false`, `""` or `"0"`. Any other stored value has the wrong PHP type and
reads as the default, as does an option never saved. The default is passed to
`get_option` as well as registered, so a read before `init` registers the
setting gets it too, and other code that calls `get_option` after `init`
without a default of its own gets the default with its PHP type. Saving a
value equal to the default stores no row (`update_option` compares the value
with what `get_option` returns), so such a site keeps following the declared
default, and changing the default in a later version changes what it reads.
A settings object reads every option of its page on each call. An option
with a stored row is autoloaded with the others, so reading it costs no
query. An option without a row (never saved, or saved equal to its default)
costs one query the first time a request reads it; WordPress then caches its
absence for the rest of the request. A hook that fires very often should
take only the settings it needs.

The filter is registered with `accepted_args` 1, because only the title is a
hook argument. An action that takes only settings is registered with
`accepted_args` 0, and its adapter has no parameters. The route adapter reads
only path values from the request.

The stock typing compile fails at the callback or handler reference, or at
the render function, when a settings parameter:

- has a class that the plugin does not list in `settings`
  ([`WPHX7325`](#wphx7325); the fix names the settings classes);
- comes before a WordPress value ([`WPHX7324`](#wphx7324)), or stands in a
  filter's first place, where the filtered value must be
  ([`WPHX7117`](#wphx7117));
- is optional or has a default ([`WPHX7034`](#wphx7034)), or is `Null<T>`
  ([`WPHX7039`](#wphx7039)); or
- repeats a settings class ([`WPHX7326`](#wphx7326)).

A route's answer cannot hold a settings object, which it would send to anyone
it answers: that field is a compile error too ([`WPHX7221`](#wphx7221)).

The plugin plan records the settings classes each callback, handler and
render function takes. The plan reader checks each again (a class of the
plugin, at most once). The reflaxe.php compile of the markup package checks
the whole render signature, and the private stock compile checks each hook
callback and route handler, so a plan rewritten to pass a settings object
where WordPress passes a value, or another settings class, fails there at the
method ([`WPHX7005`](#wphx7005)).

Limits: only these entry points, and an admin notice's message function
([Admin notices](#admin-notices)), take settings; helper code and static
initializers have no adapter and cannot read them. Only text and checkbox
settings exist, with no description, sections, custom slug, menu title, or
capability. Settings cannot be written from Haxe, and markup code reads them
only as a parameter.
`packages/cli/scripts/test-project-api.py` checks the recorded plan, the
positioned compile errors about settings (also the private compile's and
the plan check's), and, against stand-ins for the WordPress functions, the generated
page, sanitize callbacks with and without a Haxe method, readers that give the
default for values of another PHP type, a filter and an action that take a
settings object, and an intro that takes the record.
`scripts/scaffold/test-plugin-settings.py` builds a plugin with two settings
pages, a filter, a route, a block, an `admin_menu` action and an `init` action
that takes only settings, checks the generated PHP, and refuses rewritten
plans (22 in the plan reader, among them a plan that names another file as
the declaration; 3 where the plan and the editor compile disagree on the
block's name, attributes class, or attributes; 7 in the compiles that see the
source: a render function,
two hook callbacks, two fields swapped, a sanitize method dropped, a changed
default, and a text setting turned into a checkbox), and builds a plugin
with only a settings page, whose plan with the page removed fails the plan
check. On
WordPress 7.0 it checks the readers with the defaults (also `get_option`
called by other code), that saving the defaults stores no row, that a cleared
text and an unticked default-on box read back as saved, a valid save, an
invalid nonce, an array refused by a setting with and without a sanitize
method, a hostile value escaped in the field, the intro, the block and the
route's JSON, a subscriber refused, and values of another PHP type stored
directly reading as the defaults. In Chromium, both fields are changed and
saved with the keyboard alone, and axe finds nothing in the page
([what these checks cover](../../docs/testing-strategy.md#accessibility)).
WordPress's own "Settings saved." notice has no role, so a screen reader may
not announce it.

## Admin notices

An admin notice is the message at the top of an admin screen, such as
"Add an API key to start syncing." A plugin declares each one with the function that returns
its message, and options that say how and where WordPress shows it.

Before, in PHP, the notice and its condition, screens and escaping are
written by hand, with the option name and the screen ID as strings:

```php
add_action( 'admin_notices', function () {
	if ( ! current_user_can( 'manage_options' ) ) {
		return;
	}
	$screen = get_current_screen();
	if ( null === $screen || ! in_array( $screen->id, array( 'dashboard', 'settings_page_sync-board' ), true ) ) {
		return;
	}
	if ( '' !== get_option( 'sync_board_api_key', '' ) ) {
		return;
	}
	wp_admin_notice(
		esc_html__( 'Add an API key to start syncing.', 'sync-board' ),
		array( 'type' => 'warning', 'dismissible' => true )
	);
} );
```

After, in Haxe:

```haxe
WordPress.plugin({
    settings: [SettingsPage.of(SyncSettings)],
    notices: [
        AdminNotice.of(Sync.missingKey, {type: Warning, dismissible: true, capability: ManageOptions, screens: [Dashboard, SyncSettings]})
    ]
})
```

```haxe
// Sync.hx: an empty message shows no notice.
public static function missingKey(settings:SyncSettings):String {
    return settings.apiKey == "" ? tr("Add an API key to start syncing.") : "";
}
```

The settings page's screen ID comes from its class, the API key from the
typed settings object, and the escaping from the generated code. A
misspelled type (`Warnig`), a screen that is not a settings page of the
plugin, a function that returns markup as a `String`, and a function that
takes a value WordPress does not pass are compile errors at the line that
has them.

**The message function** is a public static function that takes nothing, or
settings classes of the plugin, which the notice reads as hook callbacks do
(see [Settings in hooks, routes, and render functions](#settings-in-hooks-routes-and-render-functions)).
It is also the notice's condition: an empty message shows no notice.

- Outside the markup package it returns exactly `String`: plain text, which
  the notice escapes with `esc_html`. `""` (or null) shows nothing.
- In the markup package it returns exactly `ServerMarkup`, server HXX that
  can hold a link or emphasis. WordPress puts the message in a paragraph, so
  it is inline markup: one element such as `<span>`, with text, `<strong>`,
  `<em>`, `<code>` or `<a>` in it, and no `<p>` or `<div>`.
  `Markup.empty()` shows nothing.

  ```haxe
  // markup/SyncNotice.hx
  public static function connected(settings:SyncSettings):ServerMarkup {
      if (settings.account == "") {
          return Markup.empty();
      }
      return <span>Connected as <strong>{settings.account}</strong>. <a href="https://example.com/docs/sync">Setup guide</a></span>;
  }
  ```

A string is never printed as HTML: text is escaped, and only server HXX,
which escaped every value it holds, is printed as markup. A message can be
translated with `tr` and `trn`, as any server text
([Translations](#translations-tr-and-trn)).

**The options** are optional:

| Option | Value | Default | WordPress |
| --- | --- | --- | --- |
| `type` | `Success`, `Info`, `Warning` or `Error` (`NoticeType`) | `Info` | `wp_admin_notice()`'s `type`: the color |
| `dismissible` | `true` or `false` | `false` | the `is-dismissible` class: a dismiss button |
| `capability` | a `Capability` constant or `Capability.custom("...")` | every user who can open the screen | `current_user_can()` |
| `screens` | `Dashboard`, `Plugins` (`AdminScreen`), or a settings class of the plugin, for its settings page | every screen of a site's admin | `get_current_screen()->id`: `dashboard`, `plugins`, `settings_page_<slug>` |

The constants need no import there. The notice's HTML id is the plugin slug
and the function's name in lowercase words joined by hyphens: `missingKey`
in `sync-board` gives `sync-board-missing-key`.

**The generated plugin** adds one method per notice to `admin_notices`, in
the order of the list. It checks the capability and the screen first, so the
message function runs only where the notice can show:

```php
public static function notice_missing_key(): void {
	if ( ! \current_user_can( 'manage_options' ) ) {
		return;
	}
	$screen = \function_exists( 'get_current_screen' ) ? \get_current_screen() : null;
	if ( null === $screen || ( 'dashboard' !== $screen->id && 'settings_page_sync-board' !== $screen->id ) ) {
		return;
	}
	$message = (string) \<private runtime>\sync\board\Sync::missingKey( new \<private runtime>\sync\board\SyncSettings( self::setting_sync_board_api_key(), self::setting_sync_board_account() ) );
	if ( '' === $message ) {
		return;
	}
	\wp_admin_notice( \esc_html( $message ), array(
		'type'        => 'warning',
		'dismissible' => true,
		'id'          => 'sync-board-missing-key',
	) );
}
```

A server HXX message is passed to `wp_admin_notice()` as it is. WordPress
7.0 writes its own notice markup around the message,
`<div id="sync-board-missing-key" class="notice notice-warning is-dismissible"><p>...</p></div>`,
and prints the whole notice through `wp_kses_post`, so markup that post
content may not hold, such as `<script>` or `<input>`, is removed there too.

The stock typing compile fails at the `AdminNotice.of` call or its option
for: a call without a message function ([`WPHX7062`](#wphx7062)); a message
that is a string or another expression instead of a named function
([`WPHX7026`](#wphx7026)); a message function in the markup package that
does not return exactly `ServerMarkup` ([`WPHX7059`](#wphx7059)), or one
outside it that returns `ServerMarkup` ([`WPHX7037`](#wphx7037)) or
another type than exactly `String`, also `Null<String>`
([`WPHX7352`](#wphx7352)); a parameter that is not a settings class
([`WPHX7033`](#wphx7033)), or a settings class that the plugin does not list
([`WPHX7325`](#wphx7325)); one function listed twice
([`WPHX7351`](#wphx7351)); a function name without a letter or digit
([`WPHX7362`](#wphx7362)), or two names that give one HTML id, such as
`quotaExceeded` and `quota_exceeded` ([`WPHX7363`](#wphx7363)); an unknown
type ([`WPHX7353`](#wphx7353)) or one that is not a constant written in
the call ([`WPHX7354`](#wphx7354)); a `dismissible` that is not `true` or
`false` ([`WPHX7355`](#wphx7355)); a capability that is not written in the
call ([`WPHX7356`](#wphx7356)), or that every user has, no user has, or
that is about one post or user ([`WPHX7357`](#wphx7357)); and
`screens` that is not an array literal ([`WPHX7358`](#wphx7358)), is empty
([`WPHX7361`](#wphx7361)), names a screen by string or through a type
conversion ([`WPHX7359`](#wphx7359)), names a class that `settings` does not
list ([`WPHX7364`](#wphx7364)), names a settings class called `Dashboard`
or `Plugins` by that name ([`WPHX7365`](#wphx7365)), or names one screen
twice ([`WPHX7360`](#wphx7360)). The plugin plan records each notice; the
plan reader checks a rewritten plan again, and the private compile and the
reflaxe.php compile of the markup package check each message function's real
signature ([`WPHX7005`](#wphx7005)).

Limits:

- **Dismissing does not last.** WordPress core's dismiss button only removes
  the notice from the page where it is pressed; WordPress stores nothing, so
  the notice shows again on the next screen while its function returns a
  message. A notice that stays dismissed needs a stored flag per user, which
  is not available yet (`wordpresshx-khj.1.89`); until then, make the
  message empty once the user has done what it asks.
- One type per notice: a message that changes its type is two notices, each
  with its own function and condition.
- Only the screens of a site's admin, where WordPress fires `admin_notices`:
  not the network admin (`network_admin_notices`) or a user's admin
  (`user_admin_notices`). The screens are the Dashboard, the Plugins screen
  and the plugin's settings pages; other screens, such as a post type's
  list, are not available.
- `wp_admin_notice()`'s `additional_classes` and `attributes` are not
  available, and `paragraph_wrap` is always on, so a message is one
  paragraph of inline markup. That a server HXX message holds no block
  element such as `<div>` or `<p>` is not checked yet
  (`wordpresshx-khj.1.90`); one breaks the paragraph in the browser.
- A link to one of the plugin's admin screens comes from
  `SettingsPage.url`, `PostTypes.listUrl` or `PostTypes.newUrl`, not from a
  literal (see [Links to the plugin's admin screens](#links-to-the-plugins-admin-screens)).
  A hand-typed `/wp-admin/...` starts at the root of the domain, so it breaks
  on a site served from a subdirectory:

  ```haxe
  // Before: the path and the page slug typed by hand.
  <a href="/wp-admin/options-general.php?page=sync-board">Open the settings</a>
  // After: admin_url() with the page slug that the registration uses.
  <a href={SettingsPage.url(SyncSettings)}>Open the settings</a>
  ```

  Post type screens are not available in `screens` yet.
- A notice of `AdminNotice.of` cannot show once after an action, such as a
  save: it shows whenever its function returns a message. The result of an
  [admin page's action](#admin-pages) does, and WordPress already prints
  "Settings saved." on a settings page.
- Notices in the block editor and with `wphx dev` are not checked.

`packages/cli/scripts/test-project-api.py` checks the recorded plan, the
positioned compile errors above, and the generated methods
(`test/settings-adapter/expected/NoticeAdapter.php.txt`) against stand-ins
for the WordPress functions: who sees each notice on which screen, when the
message function runs, text escaped and server HXX passed on, an empty or
null message, and no screen API. `scripts/scaffold/test-plugin-settings.py`
builds a plugin with a text notice and a server HXX notice that read its
settings, refuses rewritten plans, and checks in WordPress 7.0, over HTTP as
an administrator and a subscriber, the exact markup core prints, the screens
and the capability, a hostile setting escaped in both notices, and that both
are absent when their functions return an empty message.

## Admin pages

A settings page stores options. `AdminPage.of` is for the other kind of
screen: a page of the WordPress admin with a body of your own, such as a
table of records, and forms that run your Haxe functions.

```haxe
// src/task/board/Site.hx
WordPress.plugin({
    postTypes: [PostTypes.of(Task)],
    adminPages: [
        AdminPage.of(TaskPage.render, {capability: EditOthersPosts, load: Tasks.open, actions: [Tasks.reschedule]})
    ]
});

// src/task/board/Reschedule.hx: what the form sends
@:structInit final class Reschedule {
    public final task:PostOf<Task>;
    public final due:String;
    public final notify:Bool;
}

// src/task/board/Tasks.hx
public static function open():Array<TaskRow> {
    final tasks = Posts.list(Task, {perPage: 20, orderBy: Title, order: Asc});
    return [for (task in tasks) {id: task.id, title: task.title, due: task.meta.due}];
}

public static function reschedule(form:Reschedule):ActionResult {
    return switch Posts.update(form.task, {meta: {due: form.due, notify: form.notify}}) {
        case Updated(task): {type: Success, message: '${task.title} is due ${task.meta.due}.'};
        case Refused(_): {type: Error, message: 'You may not change ${form.task.title}.'};
        case Failed(_): {type: Error, message: '${form.task.title} could not be saved.'};
    };
}

// src/task/board/markup/TaskPage.hx
public static function render(tasks:Array<TaskRow>):ServerMarkup {
    return <table class="widefat striped">
        <thead><tr><th scope="col">Task</th><th scope="col">Due</th></tr></thead>
        <tbody>
            <for {task in tasks}>
                <tr>
                    <th scope="row">{task.title}</th>
                    <td>
                        <form action={AdminPage.action(Reschedule)} aria-label={task.title}>
                            <input type="hidden" name="task" value={task.id}/>
                            <input type="text" name="due" value={task.due} aria-label="Due date"/>
                            <label><input type="checkbox" name="notify" value="1"/>Notify</label>
                            <button class="button">Save</button>
                        </form>
                    </td>
                </tr>
            </for>
        </tbody>
    </table>;
}
```

This adds Tools > Task page, at `tools.php?page=task-board-task-page`.

Written in PHP, the same page is the code below, and WordPress reports none
of its possible mistakes: a forgotten nonce or capability check, an
unescaped title, a field name that differs between the form and the
handler, an ID of a post that the user may not edit or that is no task, or a
missing redirect, after which a reload sends the form again.

```php
add_action( 'admin_menu', function () {
	add_management_page( __( 'Task page', 'task-board' ), __( 'Task page', 'task-board' ), 'edit_others_posts', 'task-board-task-page', 'task_board_page' );
} );
function task_board_page() {
	if ( ! current_user_can( 'edit_others_posts' ) ) {
		return;
	}
	echo '<div class="wrap"><h1>' . esc_html( get_admin_page_title() ) . '</h1>';
	// ... read the stored result of the last action, delete it, and show it with wp_admin_notice()
	echo '<table class="widefat striped"><thead>...</thead><tbody>';
	foreach ( get_posts( array( 'post_type' => 'task_board_task', /* ... */ ) ) as $task ) {
		echo '<tr><th scope="row">' . esc_html( $task->post_title ) . '</th><td>';
		echo '<form method="post" action="' . esc_url( admin_url( 'admin-post.php' ) ) . '">';
		echo '<input type="hidden" name="action" value="task-board-reschedule">';
		wp_nonce_field( 'task-board-reschedule' );
		echo '<input type="hidden" name="task" value="' . esc_attr( $task->ID ) . '">';
		// ... each control, with esc_attr()
		echo '</form></td></tr>';
	}
	echo '</tbody></table></div>';
}
add_action( 'admin_post_task-board-reschedule', function () {
	check_admin_referer( 'task-board-reschedule' );
	if ( ! current_user_can( 'edit_others_posts' ) ) {
		wp_die( /* ... */ );
	}
	$task = get_post( absint( $_POST['task'] ?? 0 ) );
	if ( ! $task || 'task_board_task' !== $task->post_type || 'trash' === $task->post_status || ! current_user_can( 'edit_post', $task->ID ) ) {
		wp_die( /* ... */ );
	}
	$due = sanitize_text_field( wp_unslash( $_POST['due'] ?? '' ) );
	// ... change the task, store the result for the page
	wp_safe_redirect( admin_url( 'tools.php?page=task-board-task-page' ) );
	exit;
} );
```

### The page

- **The body** is a function of the [markup package](#server-hxx-in-the-markup-package)
  that returns `ServerMarkup`, so every value is escaped where it is
  printed. It takes what `load` returns, then settings classes of the
  plugin, if it needs any. The generated page prints WordPress's
  `<div class="wrap">` and the heading around it.
- **`capability`** is required. WordPress refuses the page to a user
  without it, and the generated page and every action check it again.
- **`load`** reads what the page shows, as a dynamic block's
  [loader](#data-from-wordpress-loaders) does: a function outside the markup
  package that takes nothing or settings classes, and returns a record, an
  `Array` of records or an `Array<String>`. Put the record's `typedef` in its own file, because the
  markup package's compile types the whole module that it is in. A result
  that does not match its type is reported with `_doing_it_wrong()`, and the
  page shows only its heading.
- **`title`** is the heading, the browser title and the menu entry. Without
  it the title is the words of the body's class name: "Task page".
- The slug is the plugin's slug and the class name in lowercase words. Two
  pages with bodies in classes of one name are a compile error.

### Forms and actions

- **The form class** is a `@:structInit final class` in its own file. It has
  one `public final` field without a default for each value that the form
  sends: a `String`, `Int` or `Bool`, or a post, as
  [`PostOf<Task>`](#the-post-that-a-form-names).
- **An action** is a function outside the markup package that takes a form
  class first, then settings classes if it needs any, and returns a
  `wordpresshx.ActionResult`. Listing it in `actions` is what makes it
  reachable. A form class belongs to one action.
- **A capability for one action**: `{run: Tasks.clear, capability: ManageOptions}`
  in `actions` lets only users with that capability run it. They need the
  page's capability too. An action listed by its name alone needs the page's.
  The page still shows the form to a user who may not send it, and answers
  that user with 403 (`wordpresshx-p200`).
- **`AdminPage.action(Reschedule)`** is the `action` of the form that sends
  the class. Server HXX writes `method="post"`, the URL of WordPress's
  `admin-post.php`, the action's name and its nonce. The compiler also
  checks the form: one control for each field, on every branch of an `<if>`,
  and no name that is not a field. Every visible `<input>` of a form needs a
  label (`WPXHXX2071`): a `<label>` around it, an `id` that a `<label for>`
  names, or `aria-label`. The compiler does not see a control or a form in
  markup that another function returns.

  | Field | Control |
  | --- | --- |
  | `String` | `<input>` of the type `text`, `search`, `url`, `tel`, `email`, `password`, `date`, `time`, `month`, `week`, `datetime-local`, `color`, `number` or `hidden` |
  | `Int` | `<input type="hidden">` with an `Int` value, or `<input type="number" required>` |
  | `Bool` | `<input type="checkbox" value="1">` |
  | `PostOf<Task>` | the controls of an `Int`, with the post's ID, such as `value={task.id}` |

- **When a form is sent**, the generated PHP checks, in this order, the
  nonce (else 403), the page's capability and the action's own (else 403),
  that the form was sent with POST and every value is of its field's type
  (else 400), and that the user may edit each post that the form names (else
  403). The values are text in
  valid UTF-8, a whole number from -2147483648 to 2147483647 without leading
  zeros or an exponent, and `1` or nothing for a box. A number input lets a
  user type `05` or `1e3`, which this check refuses; `min` and `max` limit
  its range in the browser. Your function runs only after all four. A `date` or
  `email` input is a help to the user, not a check: your function gets the
  text exactly as it was sent, also with markup or line breaks. Nothing does
  what `sanitize_text_field()` does in the PHP above. Server HXX escapes the
  text when it prints it.
- **The result** is a notice: `{type: Success, message: "..."}`, with the
  types of [`AdminNotice.of`](#admin-notices). The generated PHP keeps it for
  that user for a minute and redirects to the page, which shows it once.
  The message is text and is escaped; an empty one shows no notice. The
  notice has the role `alert` for the types `Error` and `Warning` and `status`
  for the others, the roles of a message that a screen reader announces.
  WordPress's `wp_admin_notice()` adds none by itself.

### The post that a form names

The nonce names the action, not the record, so a user who may open the page
can send any ID. The page's capability does not help: a user can have
`edit_others_posts` and still not be allowed to edit published posts.

Declare the field as a `PostOf` the post type's class, and the generated PHP
makes the check of the PHP above. The form sends the post's ID, and your
function gets the post itself, with its title and post meta:

```haxe
@:structInit final class ClearDate {
    public final task:PostOf<Task>;
}

public static function clear(form:ClearDate):ActionResult {
    // ... clear the date of form.task.id
    return {type: Success, message: '${form.task.title} was due ${form.task.meta.due}.'};
}
```

Before your function runs, WordPress must say that the user may edit that
post (`current_user_can( 'edit_post', $id )`), and `Posts.find(Task, id)` must
find it: a post of this type that is published, scheduled, a draft, pending or
private. Every other ID, also of a post in the trash or with a status that
another plugin added, gets
the same 403 page, "Nothing was changed, because the item does not exist or
you are not allowed to edit it.", so the answer does not tell which posts
exist. The post type must be in `postTypes`; another class is a compile
error. An action that restores a post from the trash cannot use `PostOf`.

- **An `Int` field is a number, and nothing checks what it means.** The
  compiler cannot tell an ID from a count, and does not guess from the
  field's name. For a post, use `PostOf`. For an ID of something else, such as
  a user or a term, the action itself must check that the user may change it.
- The check is `edit_post`. `Posts.trash`, `Posts.deletePermanently` and a
  `status` in `Posts.update` ask for `delete_post` or `publish_post` themselves
  ([Writing posts](#writing-posts-posts)). Code that changes the post in
  another way needs that check of its own.
- The post is one of the plugin's own post types. WordPress's posts and pages
  cannot be a field yet (`wordpresshx-scso`).

### Limits

- An action creates, changes and removes posts with
  [`Posts`](#writing-posts-posts). Other data, such as an option or a term,
  is written through WordPress functions that you declare as Haxe externs.
- The controls are the `<input>` types above. There is no `select`,
  `textarea` or `radio`, and `checked` cannot take a value, so a box that
  starts ticked needs an `<if>` with two inputs (`wordpresshx-uvfk`). File
  uploads are not supported.
- A form class needs a field, so a button that sends nothing, such as "Sync
  now", needs one too, such as a hidden input for a `String`
  (`wordpresshx-uvfk`).
- Pages are below Tools only, without a typed link to a page, and
  `AdminNotice.of` cannot name one in `screens` (`wordpresshx-l8h1`).
- A loader takes no query values, so a page cannot be paged or filtered
  (`wordpresshx-5rw4`). For a link to edit a post, the loader can pass
  [`Posts.editUrl(post)`](#a-link-to-edit-one-post) to markup.
- If a user sends two forms before a page loads, that page shows only the
  second answer.
- Tested on a single site, in PHP 8.4, not with `wphx dev`.

### What is checked

`packages/cli/scripts/test-admin-pages.py` compiles 36 mistakes, one change
each in a correct plugin, checks the message and its position, and compiles
again with the fix that the message names. It compares the generated methods
with a reviewed copy and runs them against stand-ins for the WordPress
functions on PHP 7.4 and 8.4. `packages/hxx/scripts/test-server.sh` compiles
the 24 mistakes in a form.

`scripts/scaffold/test-plugin-admin-page.py` builds a plugin like the one
above, refuses 13 rewritten plans, of which seven drop or weaken the
check of the post or a capability, and uses it in WordPress 7.0 over HTTP.
It checks the exact HTML of the page; a change by an editor, with quotes, a
backslash and markup in the value; the success and the error notice, each
shown once and only to that user; a change by a user who may edit only that
one task; the same 403 page for a task that the user may not edit, a post of
another type, and a task that is in the trash, of an unknown status, deleted or missing; and twelve
attacks: a missing nonce, another user's nonce, an author who opens the page
or sends the form with a nonce of their own, a mistyped value, those posts,
an action without its own capability, and markup in a title and in the
notice. Each attack is refused, and works on a copy of the plugin in which
the one check that stops it is taken out; for a deleted task, which cannot
change, the request there ends in a PHP error instead. In Chromium, a task is changed
with the keyboard alone, from the page's skip link to the notice and back to
the form, and axe finds nothing in the page's own markup. That does not show
that the page is accessible: see
[what these checks cover](../../docs/testing-strategy.md#accessibility).

## Links to the plugin's admin screens

Server HXX refuses a relative `href` literal, and a link written from the
site's root, such as `/wp-admin/options-general.php?page=sync-board`, breaks
on a site served from a subdirectory and on the other sites of a
subdirectory network. It also repeats the page slug, which the plugin
derives. Three functions give the URL of one of the plugin's own admin
screens, or of core's posts and pages, as a `ValidatedUrl`, which an `href`
takes:

| Function | Screen | Path that `admin_url()` gets |
| --- | --- | --- |
| `SettingsPage.url(SyncSettings)` | the settings page of a settings class that `settings` lists | `options-general.php?page=<page slug>` |
| `PostTypes.listUrl(Task)` | the admin list (not the public archive) of the posts of a post type class that `postTypes` declares | `edit.php?post_type=<post type name>` |
| `PostTypes.newUrl(Task)` | the screen that adds a post of that type | `post-new.php?post_type=<post type name>` |
| `PostTypes.listUrl(Post)`, `PostTypes.newUrl(Post)` | core's Posts list and Add New | `edit.php`, `post-new.php` |
| `PostTypes.listUrl(Page)`, `PostTypes.newUrl(Page)` | core's Pages list and Add New | `edit.php?post_type=page`, `post-new.php?post_type=page` |

They are written in the markup package, in a module that imports the class
it uses, `wordpresshx.WordPress.SettingsPage` or
`wordpresshx.WordPress.PostTypes` (`markup/import.hx` does not import
them):

```haxe
package sync.board.markup;

import wordpresshx.WordPress.SettingsPage;

final class SyncNotice {
    public static function missingKey(settings:SyncSettings):ServerMarkup {
        if (settings.apiKey != "") {
            return Markup.empty();
        } else {
            return <span>Sync needs an API key. <a href={SettingsPage.url(SyncSettings)}>Open the settings</a></span>;
        }
    }
}
```

The generated PHP writes the link as:

```php
'<a href="' . \esc_url( \preg_replace( '<the run-time rule>', '', \strval( \admin_url( 'options-general.php?page=sync-board' ) ) ) ) . '">Open the settings</a>'
```

- `admin_url()` makes the absolute URL of the screen in the current site's
  admin, from the site's `siteurl` option, so the link works on a site
  served from a subdirectory.
- If an `admin_url` filter returns a text that the rule for links refuses,
  such as `javascript:` or `//host`, the link is `href=""` and opens the
  current page (the exact rule is below).
- The link does not check that the viewer may open the screen (a settings
  page needs `manage_options`). Write it where they can, such as in a
  notice with `capability: ManageOptions`.
- The path holds the page slug or post type name of the plugin plan, which
  the registration uses too, so the link follows a renamed page or a `name`
  option.
- The `admin_url` filter can return anything, so the PHP keeps its result
  only when it passes a run-time rule: it starts with `https://`, `http://`,
  `mailto:`, `tel:`, `sms:`, a single `/`, `?` or `#`, or is a PHP file such
  as `index.php`; it holds only spaces and bytes that `esc_url` keeps
  (letters, digits, `-~+_.?#=!&;,/:%@$|*'()[]` and bytes from 0x80); it holds
  no `%0a`, `%0d`, `&#` or `&amp;#`; and it is at most 8,192 bytes long.
  For a query, fragment or relative PHP link, `/?` must precede the first raw colon.
  White space around it is taken away. Anything else gives `href=""`: a
  `javascript:` URL, a protocol-relative `//host` URL, and a value such as `/"/host` or
  `/&#47;host` that `esc_url` or the browser would turn into `//host`.
  `strval` makes a filter result that is not a string, such as `null`, an
  empty link instead of a `TypeError`.
- It is the rule of `Url.literal` too, which checks a literal written in the
  source at compile time. The pattern is `UrlRule.PATTERN`
  (`wordpress.hx.output._internal`), which a theme's template reader uses
  too; it matches the whole of a refused value, so the result is the empty
  string, and only the white space around an admitted one.
- `esc_url` still escapes the result where markup writes it.

ADR-012's amendment of 2026-12-18 records this run-time producer of
`ValidatedUrl` and why it needs this rule; the amendment of 2026-12-21
gives `Url.literal` the same rule, and the amendment of 2026-12-24 is about
the ordinary links that it takes.

The checks:

- A call outside the markup package is [`WPHX7703`](#wphx7703): only
  markup writes a link into HTML. The stock compiles refuse one in code
  they type, and the reflaxe.php compile one in project code that markup
  calls.
- A settings class written as a string, a variable, a call or a type
  conversion is [`WPHX7050`](#wphx7050), as for `SettingsPage.of`. A post
  type is taken as `PostTypes.saved` takes it: a string or a conversion is
  [`WPHX7981`](#wphx7981).
- A class that `settings` does not list is [`WPHX7327`](#wphx7327), and one
  that `postTypes` does not declare is [`WPHX7980`](#wphx7980). The stock
  compiles see only the signatures of markup functions, so the reflaxe.php
  compile of the markup package reports these, with the page slugs and post
  type names that wphx gives it from the plan. The editor's own compile of
  the package has no plan, and checks only the form of the class.
  A compile of the package without the plan's names is a defect of wphx
  ([`WPHX7015`](#wphx7015)), not an empty link.

Limits:

- For a single post, use [`Posts.editUrl(post)` in a loader](#a-link-to-edit-one-post).
  These helpers cover only the listed screens. Other plugins' screens
  and the network admin are outside their scope.
- A REST answer, editor code or an email cannot get one of these links yet
  (`wordpresshx-khj.1.94`).
- A multisite network is not tested; `admin_url()` gives the current site's
  admin there, as for any plugin.
- A refused `admin_url` result leaves an `<a href="">` in the markup, which
  links to the current page. This includes a filtered query such as `?at=10:30`.
  Use `?at=10%3A30` instead.
- `esc_url`'s own `clean_url` filter runs after the check, in every
  `esc_url` call of the site, and is outside it.
- A loader cannot call these functions, and a text notice outside the markup
  package cannot hold a link.

`packages/cli/scripts/test-project-api.py` checks the compile errors (also
for project code outside the package that markup calls, and a compile
without the plan's names), and compiles a fixture through reflaxe.php, whose
PHP must equal the reviewed `test/admin-urls/expected/Links.php`. It runs
that PHP with stand-ins for `admin_url`, `esc_url` and `esc_html` on the
host's PHP and in the pinned PHP 7.4 and 8.4 images. For 82 `admin_url`
results, 4 byte strings (2 that are not UTF-8, 2 of 2 MB) and 4 values that
are not strings, each link must be exactly the text written
by hand: the result, the result without the white space around it, or `""`.
`Url.literalRejection` must admit exactly the URLs that stay unchanged. `scripts/scaffold/test-plugin-settings.py` checks in WordPress 7.0
an admin notice's link and a settings page intro's link; `admin_url`
filters that return `javascript:`, `//host`, `/\host`,
`/"/host`, `/%0a/host`, `/&#47;host` and `/&#9;/host` URLs, a URL with a
quote and a script, `null`, and `mailto:`, `?page=`, `http` and `https` URLs, which it keeps; and the links
with WordPress served from `/blog/`, which open their pages.
`scripts/scaffold/test-plugin-content.py` checks an admin footer's links to
a post type's list and its Add New screen, and to core's Posts and Pages and
their Add New screens, which open those screens; the post type's Add New
link is the one WordPress's own list screen writes.

## Post types and post meta

For posts that visitors send or must not see, such as messages, bookings or orders, set
[`hiddenFromVisitors: true`](#posts-that-visitors-cannot-see).

A custom post type is one class whose fields are its post meta. Each
field's initializer is the default, `@:label` names it, and everything
WordPress needs is derived:

```haxe
package task.board;

@:structInit final class Task {
    @:label("Due date") public final due = "";
    public final done = false;
    public final estimate = 1;
}
```

```haxe
WordPress.plugin({
    postTypes: [
        PostTypes.of(Task, {
            plural: "Tasks",
            menuIcon: "list-view",
            hasArchive: true,
            sanitize: {due: Tasks.cleanDue},
            auth: {estimate: ManageOptions}
        })
    ]
})
```

What wphx derives:

| Value | Rule | For `Task` in `task-board` |
| --- | --- | --- |
| Post type name | The option prefix (the plugin slug with underscores, then `_`), then the class name in snake case; `name` names another one | `task_board_task` |
| [URL slug](#the-address-of-a-post-type-or-taxonomy) | The class name in kebab case, for the posts and the archive; `urlSlug` gives another one | `/task/` |
| Labels | Made from `singular` (the class name in words) and `plural` (`singular` and `s`), as WordPress makes its own from "Post" and "Posts" | "Tasks", "Add Task", "No tasks found.", and 22 more |
| Editor features | `supports`, or `[Title, Editor]`; `custom-fields` is added when the type has meta | `title`, `editor`, `custom-fields` |
| Meta key | `_`, the option prefix, then the field in snake case; `@:key("...")` names another one | `_task_board_due`, `_task_board_done`, `_task_board_estimate` |
| Meta type and default | `String`, `Bool`, `Int` or [an enum abstract over `String`](#a-meta-field-with-a-fixed-set-of-values), and the initializer, a literal or an inline constant | `string` `""`, `boolean` `false`, `integer` `1` |
| Meta label | `@:label("...")`, or the field name in words | "Due date", "Done", "Estimate" |

The name is stored in every post. Renaming the class, or the plugin slug,
changes the name and WordPress no longer shows the existing posts; set
`name` to keep the old one. WordPress allows 20 characters, so a long class
or slug needs `name` from the start: the compile error suggests a short one
made of the slug's initials, such as `rcp_ingredient` for `recipe-cards-pro`.
`register_post_type` replaces a type of the same name without a warning,
which is why the default starts with the plugin's prefix.

By default, meta keys start with `_`, so the Custom Fields box does not
show them. Use `Editor.metaPanel` to edit these fields in the block editor.
The classic editor has no panel for them.

Name an existing key with `@:key("...")` to keep its values and edit it
through the REST API and the panel. If the key has no leading `_`, turn
off Custom fields in the block editor preferences before you start
editing these posts. Applying that change reloads the page. Leaving the
box enabled can send an old value even when you edit a different field.

Values stored before the plugin was active are read as they are. A `Bool`
row that other code stored as `''` reads as false, but the REST API answers
500 to a reset of it with `null` until the value is written again.

The options object is optional; its fields are `name`, `urlSlug`, `singular`,
`plural`, `supports`, `hierarchical`, `hasArchive`, `hiddenFromVisitors`
([below](#posts-that-visitors-cannot-see)), `menuIcon`, `sanitize`
and `auth`. `supports` lists `PostTypeSupport` constants, which need no
import there: `Title`, `Editor`, `Author`, `Thumbnail`, `Excerpt`,
`Comments`, `Trackbacks`, `Revisions`, `PageAttributes`, `PostFormats` and
`CustomFields`; `supports: []` gives a type without any of them.
`hierarchical: true` lets a post have a parent, which the editor offers only
with `PageAttributes`. `menuIcon` names a Dashicons icon without
`dashicons-`; the name's shape is checked, not that the icon exists. The
labels are every one of WordPress 7.0's that names the type, except
`item_link_description`, which reads "A link to a post." in the navigation
block.

The generated plugin:

- registers each type with `register_post_type` on `init`: public, in the
  REST API (so in the block editor), with `capability_type` `post`, so the
  same users may edit tasks as may edit posts;
- registers each meta value with `register_post_meta` for that type only:
  single, with its type, label and default, in the type's REST API with the
  schema of its type (an `Int` also with Haxe's range, so the REST API
  answers 400 `rest_out_of_bounds` for a larger number; a closed set also
  with its words), a sanitize callback and an auth callback;
- registers the types and flushes the rewrite rules when the plugin is
  activated (WordPress activates a plugin after `init`), and unregisters
  them and flushes again when it is deactivated, so the URLs work at once
  and are gone after deactivation.

An update to an active plugin does not flush: WordPress deactivates and
reactivates it without calling these methods (`Plugin_Upgrader` and
`update.php` pass `silent`). After you add a type, rename its class or change
`urlSlug` or `hasArchive`, deactivate and activate the plugin, or save Settings >
Permalinks ([what happens until then](#the-address-of-a-post-type-or-taxonomy)). Renaming the class changes the URL slug even when `name` keeps
the type name, unless `urlSlug` gives it.

**Who may write a meta value.** Every meta value has a generated
`auth_callback`. It allows a user to add, change or delete the value only
when the user may edit that post (`edit_post`) and, for a field listed in
`auth`, also has that capability, checked with `user_can` for the user that
WordPress asks about; a user or post ID that is not a positive integer is
refused. WordPress asks it through `map_meta_cap`, which the REST API checks
before it writes or deletes meta. Without an auth callback, WordPress would
refuse every REST write of a protected key. This is the answer by default:
as for any plugin, a later filter on the same hook, WordPress's
`map_meta_cap` and `user_has_cap` filters, and a network's super admins can
change it. An `auth` capability that every user has (`exist`), that no user
has (`do_not_allow`), or that WordPress checks for one object (`edit_post`)
is a compile error. [`Posts.update`](#writing-posts-posts) asks it
for each field it writes. WordPress's own `update_post_meta` and the other
meta functions write without asking any auth callback, as in any WordPress
plugin.

**A value that did not change.** WordPress's REST API skips the check for a
value that would store what the post's stored row holds: the value
sanitized as the REST API sanitizes it (the schema's sanitizing, then the
meta's sanitize callback), as text, against the row. A post that stores no
row for a field shows the field's registered default instead. And the block
editor sends every meta value of the post, at the value it read, whenever it
saves a change to any of them: core-data merges each meta edit into the
whole `meta` object (`mergedEdits: {meta: true}` in Gutenberg's
`packages/core-data/src/entities.js`); checked in WordPress 7.0 by
`scripts/scaffold/test-plugin-meta-panel.py`.
So for a post type with a field in `auth`, wphx also adds a filter on
`rest_pre_insert_<name>`, which WordPress runs for a REST update after its
permission check and before it saves the post. For each field in `auth`, the
filter leaves a value out of the request's meta only when all of these hold:

- the user may not write it (`edit_post_meta`, as the REST API asks);
- the post stores no row for it, and reads the registered default
  (`get_post_meta`; another plugin's `default_post_metadata` filter could
  make it read something else);
- the value passes the field's REST schema;
- the value, sanitized as above and as text, equals the default as a row
  would hold it (`'1'` or `'0'` for a `Bool`, the decimal text of an `Int`).

That is WordPress's own test with the default in place of the row. So a
value that the field's sanitize method turns into the default (such as the
default with spaces around it, for a method that trims) is left out too, as
WordPress would not write it over a row that held the default; and a
default that the field's own sanitize method would change is never left
out, so sending it is refused as before. A user without the capability may
then save a post with the values they read, and nothing is stored for that
field. Every other value is still refused with `rest_cannot_update`, also
the default sent over a stored row that holds another value (such as a value
that someone else saved after the user read it). A user who may write a
field stores what they send, the default too, because the REST API writes
every value the request holds.

**Creating a post through REST.** Omit fields the user cannot write, even
when sending the default. The filter runs before the new post has an ID,
so it leaves the request alone. WordPress inserts the post before it
checks the write to that field. For the `task-board` plugin above on
WordPress 7.0, a contributor who includes `"meta": {"_task_board_estimate": 1}`
when creating a draft gets HTTP 403 (`rest_cannot_update`). The draft
exists and reads the default of 1 without a stored estimate. Check for
the post before sending another create request, or you may create a
duplicate.

**What may be stored.** Every meta value has a generated
`sanitize_callback`. A value of the field's type goes through the Haxe method
that `sanitize` names, `(value:T) -> T`, or is stored as it is. For a `Bool`,
the forms that WordPress stores and copies count too (`'1'`, `''`, `'0'`,
`1`, `0`), and the value is stored as `'1'` or `'0'`: WordPress would store
`false` as `''`, which its REST API then refuses to reset with `null`. For an
`Int`, its canonical decimal text (`'42'`, not `'042'`) within Haxe's range
counts too, as for a hook argument, and the Haxe method's result must be
within that range as well (stock Haxe does not keep an `Int` within 32 bits
on PHP). So the method only ever gets a value of its own type:

| Field | WordPress passes | The Haxe method gets |
| --- | --- | --- |
| `String` | text | that text |
| `Bool` | `true`, `1`, `'1'` | `true` |
| `Bool` | `false`, `0`, `'0'`, `''` | `false` |
| `Int` | an int from -2147483648 to 2147483647, or its canonical decimal text | that `Int` |
| enum abstract | the word of one of its constants, exactly | that constant |
| any | anything else, such as `null`, an array, a float, or a `Bool` for an `Int` | nothing; the default is stored |

WordPress does not pass the post to a sanitize callback, so the
stored value cannot be kept: any other value is stored as the field's
default, and `_doing_it_wrong()` reports it, once for each call; WordPress
calls the callback twice when `update_post_meta` adds a key that the post
did not have. The REST API checks a value against the schema before it gets
there. WordPress may call the method more than once for one write, and a
stored value saved again passes through it again, so it must give the same
result for the same value and for its own result.

A `String` field stores any text, also markup, as it was sent: server HXX
escapes it where a page prints it, and keeps a character reference that the
text already holds, so a stored `&lt;` shows as `<`. Neither WordPress nor wphx limits its
length, so a contributor can store a million characters. Limit it in the
field's sanitize method, such as
`StringTools.trim(StringTools.trim(value).substr(0, 200))`, which counts
characters, not bytes. WordPress refuses invalid UTF-8 itself: a JSON request
with it answers 400, and its database layer does not store it.

**Reading.** Every meta value is in the type's REST API, so anyone who may
read a post may read its meta: the meta of a published post is public. That of a type
with `hiddenFromVisitors` is not in the REST API.

These are compile errors at the line that causes them: a post type class
that is not a `@:structInit final class` with only `public final` fields, a
class name with digits or two capitals in a row, a field of another type
than `String`, `Int`, `Bool` or an enum abstract over `String`, a default that is not a constant, unknown
field metadata, a derived name longer than 20 characters, a `name` that is
not a lowercase letter followed by lowercase letters, digits and `_`, a name
or URL slug that WordPress uses itself (its post types, taxonomies and query
variables, the starts of its REST routes such as `media` for a name, and of
its own URLs such as `page`, `feed` and `rss` for a URL slug), a class
listed twice, two types with one name or one URL slug, a `urlSlug` that is not a string literal of
lowercase words and digits joined by hyphens, a `supports` that is
not an array of constants, names a feature that does not exist or lists one
twice, a `hierarchical`,
`hasArchive` or `hiddenFromVisitors` that is not `true` or `false`, a `menuIcon` that is not
lowercase words joined by hyphens or that starts with `dashicons-`, a meta
key with other characters, one that WordPress uses itself (such as
`_thumbnail_id` and `footnotes`), two fields with one key or with names that
differ only in letter case, a
`sanitize` method of another type, `sanitize` or `auth` for a field the class
does not have or for a class without fields, an `auth` capability that is not
a constant written in place, and a hook callback with the name of a generated
method. The codes are `WPHX7934`, `WPHX7951` to `WPHX7972` and the shared ones for
classes, options and callbacks ([Codes](#codes-of-the-compile-time-checks)).

WordPress forms REST save hooks from the names of post types and
taxonomies exposed in the REST API. A hidden type or a taxonomy attached
only to hidden types has no such hook.
WordPress already uses `rest_after_insert_comment`, `rest_after_insert_user` and
`rest_after_insert_application_password` for other kinds of data. Choose
a prefixed name such as `ht_comment` to avoid sharing a hook. You can
still use `urlSlug: "comment"` for the public address.

Limits: one type per class, public, in the REST API and with the
capabilities of posts, or [hidden from visitors](#posts-that-visitors-cannot-see); meta of the plugin's own types only (none on `post`
or `page`), single values of `String`, `Int`, `Bool` or an enum abstract over
`String` only, all in the REST API;
a meta panel in the block editor only, with one control per field, chosen by
its type or given in `controls`; plugin code reads the posts and their meta with
`Posts.find` and `Posts.list` ([The plugin's post types](#the-plugins-post-types-postsfind-postslist-and-termsforpost))
and writes the meta with `Posts.update` ([Writing posts](#writing-posts-posts));
uninstalling keeps the posts and their meta; a
network-wide activation flushes the rewrite rules of the main site only.

`packages/cli/scripts/test-project-api.py` compiles each compile error and
checks its text and line, checks the plan of a positive fixture against a
hand-written one, compares the generated methods with a reviewed copy and
runs them against stand-ins for the WordPress functions on PHP 7.4 and 8.4:
every sanitize rule, a Haxe method's `Int` result outside the range, and the
auth answers, also for user and post IDs that are not positive integers.
It gives the sanitize callback of a closed set `null`, an array, an unknown
word, another letter case and a trailing space. `scripts/scaffold/test-plugin-meta-panel.py`
checks a closed set in WordPress 7.0: core's REST API refuses an unknown word,
the plugin's own code reads one that is left in the database as the default,
lists it under the default and writes over it, and the panel shows the list.
`scripts/scaffold/test-plugin-content.py` builds a plugin with `wphx build`,
refuses rewritten plans about its post type, installs it in WordPress 7.0 with pretty
permalinks and checks over HTTP: the registered type and meta, the stored
rewrite rules, the REST schema, a contributor creating a task with meta
through the REST API (the Haxe method trims the date), refusals for a
contributor and an editor without `manage_options` writing `estimate` (also
deleting it, and sending its default on a task without a stored one), a
second contributor, a subscriber and a visitor (403, 403, 403 and 401),
out-of-range and non-integer values (400), a reset with `null` of an `Int`
and of a `Bool` stored as false and as true, the public meta of a published task, the
task's URL and the archive, writes with `add_post_meta` and
`update_post_meta` of each type and of wrong types, the answer of each auth
callback when WordPress's filter asks it for five users and a visitor, with
`$allowed` true and false, and that deactivation removes the type and its
URLs. It also sends markup, control characters, serialized PHP and a million
characters, as a contributor through the REST API and with
`update_post_meta`, and checks what is stored and what the settings page then
shows an administrator; a copy of the plugin without its protections fails
each of these checks.

### The address of a post type or taxonomy

The posts of a type are at `/<URL slug>/<post>/`, its archive at `/<URL slug>/`, and the
terms of a taxonomy at `/<URL slug>/<term>/`. The URL slug is the class name in kebab case,
so `Notice` gives `/notice/`.

**All plugins of a site share these addresses.** The name that WordPress stores starts with the
plugin's slug (`front_desk_notice`), but the URL slug does not. When two active plugins have a post type class
`Notice`, WordPress shows the posts of only one of them at `/notice/`. The pages of the other
answer 404, without a message. The build of a plugin cannot see the other plugins of a site. `urlSlug` gives
an address of your own:

```haxe
postTypes: [PostTypes.of(Notice, {urlSlug: "front-desk-notices", hasArchive: true})],
taxonomies: [Taxonomies.of(Subject, {urlSlug: "front-desk-subjects", postTypes: [Notice]})]
```

The posts are then at `/front-desk-notices/<post>/`, and `link` of a post gives that URL. The option changes the
address only: the name of the type, the REST API's `/wp/v2/front_desk_notice` and the stored posts stay
the same. Choose the URL slug before the first release, because links to the old address can break.

`urlSlug` is a string literal of lowercase words and digits joined by hyphens, with at least one letter
([`WPHX7934`](#wphx7934)). One that WordPress or another post type or taxonomy of the plugin uses is a compile error
([`WPHX7957`](#wphx7957)), and so is the option on a type with `hiddenFromVisitors`, which has no pages
([`WPHX7931`](#wphx7931)). It has no `/`, so an address of two parts, such as `/docs/notices/`, is not possible.

**After an update that changes the address, someone must flush the rewrite rules of each site.** WordPress keeps
these rules in the option `rewrite_rules`, and makes them again only when something asks for it. Activation of
the plugin does, but an update does not run it. Until then, with pretty permalinks:

- the plugin's links already have the new address, and it answers 404;
- the old address still answers.

To flush the rules, save Settings > Permalinks, run `wp rewrite flush`, or deactivate and activate the plugin. Say so in the
notes of the release. After that, the old address is gone. WordPress keeps no redirect from it; it may send a visitor
of an old link to a post with the same name, but it only guesses. The same is true when you rename the class of a type without
`urlSlug`: to keep the address, set `urlSlug` to the old one.

`scripts/scaffold/plugin-content-hidden.py` checks in WordPress 7.0 that two plugins with a class `Notice` both show their
pages, and what the new and the old address answer after such an update.

### Posts that visitors cannot see

`PostTypes.of` gives every post a page. That is wrong for the messages, bookings or
orders that visitors send. `hiddenFromVisitors: true` makes a type without pages. This plugin
stores what a visitor sends to `/wp-json/front-desk/v1/messages`, and shows it on an admin page:

```haxe
// src/front/desk/Site.hx
WordPress.plugin({
    postTypes: [PostTypes.of(Message, {hiddenFromVisitors: true, menuIcon: "email"})],
    routes: [Rest.post("/messages", Public, Messages.send)],
    adminPages: [AdminPage.of(InboxPage.render, {capability: EditOthersPosts, load: Messages.inbox})]
})

// src/front/desk/Message.hx
@:structInit final class Message {
    public final sender = "";
}

// src/front/desk/Received.hx
typedef Received = {
    final sender:String;
    final text:RenderedContent;
}

// src/front/desk/Messages.hx
typedef Sent = {
    final sender:String;
    final text:String;
}

final class Messages {
    public static function send(body:Sent):{final sent:Bool;} {
        return switch Posts.createWithoutPermissionCheck(Message, {
            title: tr("Message from a visitor"),
            content: body.text,
            status: Publish,
            meta: {sender: body.sender}
        }) {
            case Created(_): {sent: true};
            case Refused(_) | Failed(_): {sent: false};
        };
    }

    public static function inbox():Array<Received> {
        return [
            for (message in Posts.list(Message, {perPage: 20}))
                {sender: message.meta.sender, text: Posts.renderedContent(message) ?? Posts.noContent()}
        ];
    }
}

// src/front/desk/markup/InboxPage.hx
public static function render(messages:Array<Received>):ServerMarkup {
    return <ul>
        <for {message in messages}>
            <li><strong>{message.sender}</strong><div>{message.text}</div></li>
        </for>
    </ul>;
}
```

A visitor's request needs `createWithoutPermissionCheck`, because `Posts.create` asks for the
right to edit the posts of others, as wp-admin does for this type.

No post of the type has a page, and the type has no archive. WordPress leaves its posts out of the site's search,
feeds, sitemaps and REST API.

| Who | In wp-admin | What `Posts.find` and `Posts.list` can give |
| --- | --- | --- |
| visitor, and code without a user | nothing | no post |
| other users | no menu entry, list or edit screen, also not for a post that they are the author of | their own posts |
| users with `edit_others_posts`, by default editors and administrators | the menu entry, the list, the edit screens | every post |

For this type, `Publish` does not mean "for everybody": a published post is read as a draft is, by its author and by who may
edit it. `Posts.renderedContent` and `Terms.forPost` follow the same rule. As for every type, `Posts.list`
gives published posts only, unless you name another [`status`](#several-statuses), and `Posts.find` gives a post of any status. To
show such posts to everybody, say so: `Posts.listWithoutPermissionCheck(Message, {status: Publish})`, or
`Posts.findWithoutPermissionCheck`, which gives a post of any status.

**Put nothing confidential in the title.** Some screens of WordPress can still show the title of a post to
signed-in users who may write posts. The plugin above keeps what a visitor wrote in the content and the meta.

What the generated registration says, and why:

- `'public' => false` and `'show_ui' => true`: no pages, but screens in wp-admin. The type is then not
  viewable (`is_post_type_viewable`), so [`Posts.renderedContent`](#the-content-of-a-post-storedcontent-and-renderedcontent) takes a script
  out of the content when it prints it, also one that an administrator's request stored.
- `'rewrite' => false`: with a URL slug, WordPress would answer `/message/hello/` with the home page, not with 404.
- `'show_in_rest' => false`: WordPress's REST API gives a published post to everybody, also one of a
  type that is not public. The block editor needs that API, so WordPress opens these posts in
  the classic editor. That editor shows no panel or sidebar of the plugin, so it has no typed control for a meta value:
  show them on an [admin page](#admin-pages) of your own.
- `'capabilities'`: opening the list or an entry, and writing or deleting one, needs `edit_others_posts` or `delete_others_posts`, which
  editors and administrators have. With the capabilities of posts, every contributor could open the list.

A taxonomy whose post types are all hidden is hidden too, and only users with `edit_others_posts` may assign its
terms (`assign_terms`) or look them up in wp-admin. WordPress's Categories, Tag Cloud and Terms Query blocks
can still print the terms of a taxonomy that is not public, when somebody who writes posts names it. A taxonomy that is also on
another post type stays public, and shows the names of all its terms and how many posts have each.

These contradict the option, and are compile errors: `urlSlug` and `hasArchive: true`, and `Comments` or `Trackbacks`
in `supports`, because WordPress's feed of comments and its Latest Comments block show
comments on published posts of every type ([`WPHX7931`](#wphx7931)); reading the `link` of such a post
([`WPHX7932`](#wphx7932)); `PostTypes.restSaved` ([`WPHX7933`](#wphx7933)); and
`Editor.metaPanel` or a sidebar for the type ([`WPHX7623`](#wphx7623)). The check of `link` finds a post that
your code holds as `PostOf<Message>`, not one that it copied to a record type of its own.

What the option does not do:

- Files in the media library are not hidden: an image that a visitor sent has a public URL, and a file that is attached to a
  published message can show the message's title.
- A type that was public before keeps its old comments, which stay in the comment feed and open until you close or remove
  them, and caches and search engines keep the old pages.
- Uninstalling the plugin keeps the posts, which here are the messages of visitors.
- Another plugin can still show the posts or change the registration.

After you add the option to
an active plugin, deactivate and activate it, or save Settings > Permalinks, so that the old URLs go.

`scripts/scaffold/plugin-content-hidden.py` checks this in WordPress 7.0 as a visitor and as users of five roles, and that the
checks fail on copies of the plugin without `public`, `show_in_rest`, one of the capabilities, or the rule of `Posts.find`.

### A meta field with a fixed set of values

An enum abstract over `String` names every value that a field may hold. A
constant is its word in PHP, in the database and in JSON, and Haxe code uses
the names:

```haxe
enum abstract Shelf(String) {
    final Fiction = "fiction";
    @:label("Non-fiction") final NonFiction = "non-fiction";
    final Reference = "reference";
}

@:structInit final class Book {
    public final author = "";
    public final shelf = Shelf.Fiction;   // the default
}
```

```haxe
final shelved = Posts.list(Book, {meta: {shelf: Reference}});
final moved = Posts.update(book, {meta: {shelf: NonFiction}}).match(Updated(_));
final room = switch book.meta.shelf {     // a constant left out is a compile error
    case Fiction | NonFiction: "main hall";
    case Reference: "reading room";
};
```

Written by hand, the words are in the registration, in the sanitize callback,
in each read and again, with their labels, in the editor's JavaScript:

```php
register_post_meta( 'library_book', '_library_shelf', array(
    'type'              => 'string',
    'single'            => true,
    'default'           => 'fiction',
    'show_in_rest'      => array( 'schema' => array( 'enum' => array( 'fiction', 'non-fiction', 'reference' ) ) ),
    'sanitize_callback' => 'library_sanitize_shelf',   // in_array( $value, array( ... ), true ), or the default
    'auth_callback'     => 'library_may_edit_book',
) );
$shelf = get_post_meta( $post_id, '_library_shelf', true );   // any word that the database holds
```

What the type gives:

- the REST schema's `enum`, so WordPress's REST API answers 400
  `rest_not_in_enum` for another word;
- the sanitize callback, which stores only a word of the set. A `sanitize`
  method takes and gives the type, `Shelf -> Shelf`;
- reads that always give a constant. A stored word that the set does not
  have (written before you removed the constant, or past WordPress's
  functions; `Fiction` and `fiction ` are not `fiction` either) reads as the
  field's default, and stays in the database until something writes the field.
  WordPress's REST API gives `null` for it;
- filters that agree with the reads: `{shelf: Fiction}`, the default, also
  finds the posts that store no word or an unknown one. `Posts.find` takes no
  default: as for every other field, it finds nothing by it, also not a post
  that stores the word, because the default tells no post from another;
- a list to choose from in
  [`Editor.metaPanel`](#editor-entries-sidebars-stores-and-code-that-runs-when-the-editor-loads),
  with the constants in the type's order. A choice is labelled with the constant's name
  in words ("Reference"), or with its `@:label`, translated with the plugin's
  slug.

**Make the default the safest constant**: `Closed`, `Private` or `Draft`, never
`Open` or `Public`. An unknown stored word reads as the default, and when
another plugin writes a word that the set does not have, the sanitize callback
stores the default in place of the word that was there.

Which spelling goes where today:

| Place | A closed set is |
| --- | --- |
| Post meta | an enum abstract over `String` |
| A route's `query`, body and answer ([REST routes](#rest-routes)), and a loader's result | an enum abstract over `String` or `Int` |
| [An attribute of a block](#a-block-attribute-with-a-fixed-set-of-values), static or dynamic | an enum abstract over `String` |
| A field of a settings class, a value of a block's context | not possible yet: a `String` that your code checks |

An attribute of a static block may also be a Haxe `enum` with
`@:wpValue("...")` on each constructor, the only form before; it keeps working.

A Haxe `enum` is not a meta type: its values are PHP objects, so each word
would need a conversion. The compile error shows the same set as an enum
abstract.

Compile errors: an enum abstract over another type and a Haxe `enum`
([`WPHX7056`](#wphx7056)), one without constants ([`WPHX7045`](#wphx7045)),
with a constant that is not a literal or has no value, such as `final Fiction;`,
whose word would change with its name ([`WPHX7044`](#wphx7044)), with two
constants of one value or of values that differ only in letter case
([`WPHX7065`](#wphx7065)), with a value outside printable ASCII
([`WPHX7066`](#wphx7066)) or with a space at one end ([`WPHX7067`](#wphx7067)), one that converts `from String`,
through which any text could enter ([`WPHX7043`](#wphx7043)), a `private` one
([`WPHX7028`](#wphx7028)), and a default that is no constant of it
([`WPHX7058`](#wphx7058)). To rename a constant, keep its value: a post stores the
value, and a changed one no longer matches it. A label is printable ASCII too;
its translation may hold any text.

### Taxonomies

A taxonomy is an empty class, listed in `taxonomies` with the post types
whose posts its terms belong to:

```haxe
// src/task/board/Topic.hx
@:structInit final class Topic {}

// src/task/board/Label.hx
@:structInit final class Label {}
```

```haxe
WordPress.plugin({
    postTypes: [PostTypes.of(Task)],
    taxonomies: [
        Taxonomies.of(Topic, {postTypes: [Task, Post], hierarchical: true}),
        Taxonomies.of(Label, {postTypes: [Task]})
    ]
})
```

`postTypes` is required. It names each post type by its class in
`postTypes`, or as `Post` or `Page`, the posts and pages of WordPress itself
(`CorePostType`, which needs no import there), never as a string, so a
renamed or removed post type class is a compile error here too. A
hierarchical taxonomy has parent terms, as categories do; a flat one, the
default, is like tags. The other options are `name`, `urlSlug`, `singular` and
`plural`. What wphx derives:

| Value | Rule | For `Topic` in `task-board` |
| --- | --- | --- |
| Taxonomy name | As for a post type: the option prefix, then the class name in snake case, at most 32 characters; `name` names another one | `task_board_topic` |
| [URL slug](#the-address-of-a-post-type-or-taxonomy) | The class name in kebab case, for each term's archive; `urlSlug` gives another one | `/topic/<term>/` |
| Labels | Made from `singular` and `plural` as WordPress makes its own from "Category" and "Categories" for a hierarchical taxonomy, and from "Tag" and "Tags" for a flat one | "Topics", "Parent Topic", "Add Topic", and 15 more |

WordPress stores the name with every term, so renaming the class, or the
plugin slug, hides the existing terms unless `name` keeps the old one. The
labels are every one of WordPress 7.0's that names the taxonomy, except
`item_link_description`, which reads "A link to a category." or "A link to
a tag." in the navigation block.

The generated plugin:

- registers each taxonomy with `register_taxonomy` on `init`, before the post
  types: public, in the REST API, and with `show_admin_column`, which asks
  WordPress for a column in the post list of each of its post types, also on
  core's Posts list when the taxonomy names `Post`. A taxonomy whose post types
  are all [hidden from visitors](#posts-that-visitors-cannot-see) is neither
  public nor in the REST API;
- keeps WordPress's default capabilities, except that only users with
  `edit_others_posts` may assign the terms of such a hidden taxonomy: managing, editing and deleting
  terms needs `manage_categories` (administrators and editors), assigning
  them needs `edit_posts`. Through the REST API, creating a term of a
  hierarchical taxonomy needs `manage_categories`, and of a flat one
  `edit_posts`, so a contributor may add labels but not topics;
- registers the taxonomies with the post types and flushes the rewrite
  rules when the plugin is activated, and unregisters both and flushes
  again when it is deactivated, as for the post types. An update does not
  flush: after you add a taxonomy to an active plugin or change its `urlSlug`,
  deactivate and activate the plugin, or save Settings > Permalinks.

A taxonomy only of post types with `hiddenFromVisitors` is
[hidden too](#posts-that-visitors-cannot-see).

These are compile errors at the line that causes them: a taxonomy class that
is not a `@:structInit final class`, one with fields (which would be term
meta), a class name with digits or two capitals in a row, a derived name
longer than 32 characters, a `name` that is not a lowercase letter followed
by lowercase letters, digits and `_`, a name that WordPress uses itself or
that another taxonomy or a post type of the plugin has (WordPress gives each
the query variable of its name), a URL slug that WordPress or another post
type or taxonomy of the plugin uses, a `urlSlug` that is not a string literal of lowercase words and
digits joined by hyphens, a class listed twice, no `postTypes`, a
`postTypes` that is not an array literal, a post type that is not declared,
a reference written as a string or another expression, and one post type
named twice. The codes are `WPHX7973` to `WPHX7982`, `WPHX7931`, `WPHX7934`, `WPHX7951`, `WPHX7954`,
`WPHX7957` and the shared ones for classes and options
([Codes](#codes-of-the-compile-time-checks)).

Limits: a taxonomy attaches only to the plugin's post types, `Post` and
`Page`, so not to another plugin's type or to `attachment`; no term meta; no
default term; no capabilities of your own; a child term's URL does not
include its parent; no option takes a taxonomy out of public view or the REST
API, only post types that are all hidden do; plugin code reads a post's terms with
`Terms.forPost` and filters a list by one term; the block
editor's term panels, the post list's column and the wp-admin term screens
are not checked in a browser; uninstalling keeps the terms.

`packages/cli/scripts/test-project-api.py` checks each compile error, the
plan of a fixture with a hierarchical and a flat taxonomy against a
hand-written one, and the generated registration against a reviewed copy and
stand-ins for `register_taxonomy`. `scripts/scaffold/test-plugin-content.py`
refuses seven rewritten plans about the taxonomies and checks in WordPress
7.0: each taxonomy as `get_taxonomy` describes it (post types, rewrite,
query variable, capabilities and labels), that `init` runs the taxonomies'
registration before the post types', the stored rules of the term URLs, the
taxonomy in the REST API, a contributor and a visitor refused a topic (403
and 401), a subscriber and a visitor refused a label (403 and 401), an editor
creating a topic and a child topic, a contributor creating a label and a
task with a topic and a label, which read back, a core post with a topic and
without the label field, the term archives on the public site, and that
deactivation removes the taxonomies and their URLs.

### Post type references and saved posts

Where `WordPress.plugin` names a post type, it takes a post type reference:
a class in `postTypes`, which stands for the post type's name, or `Post` or
`Page`. A reference is checked where it is written: a class that is not
declared as a post type, a string, or any other expression is a compile
error (`WPHX7980`, `WPHX7981`). References name the post types of a taxonomy,
the post types of an editor sidebar (which also takes names in quotes), and
the post type of `PostTypes.afterSave`, `PostTypes.saved` and
`PostTypes.restSaved`. The editor script reads a sidebar's
references without typing them, by the class names that `postTypes` writes,
so the server compile refuses a sidebar reference that the editor script
would read as another post type or not find (`WPHX7983`): name the class by
its own name, not an `import ... as` alias or a typedef, in `PostTypes.of`
and in the sidebar. Code under `#if` that gives the two compiles different
`postTypes` is not checked.

`PostTypes.listUrl(Task)` and `PostTypes.newUrl(Task)` link markup to a
post type's admin screens; they take a class that `postTypes` declares, or
`Post` or `Page` (see [Links to the plugin's admin screens](#links-to-the-plugins-admin-screens)).

A sidebar that names one of the plugin's own post types in quotes, such as
`postTypes: ["task_board_task"]`, still compiles, with the warning
`WPHX7611` at the name, which suggests the class: the class follows a
renamed class or a changed `name`, and a name in quotes does not. A name of
another plugin's post type gets no warning. To follow a rename, write
`postTypes: [Task]`.

Three actions run when a post of a type is saved. For code that should run
"on save", use `PostTypes.afterSave`: it runs once for every save, from PHP
or REST, after WordPress has written the post's terms and meta. A callback of
`afterSave` or `saved` does not run for a save that it makes itself, so it can
change the post ([Writing posts](#writing-posts-posts)).

```haxe
hooks: [Hook.action(PostTypes.afterSave(Task), Tasks.onSave)]

public static function onSave(postId:Int, update:Bool):Void { // update: false when the save created the post
    final task = Posts.find(Task, postId); // null for an auto-draft
    if (task == null) return;
    final topics = Terms.forPost(Topic, task); // the meta and terms this save wrote, from PHP or the block editor
}
```

Use one of the other two only when you need what they do differently:

- `PostTypes.saved` runs earlier, inside `wp_insert_post`, before a REST
  save writes the request's terms and meta: use it to read them as they
  were before a REST update.
- `PostTypes.restSaved` runs only for a REST save, and passes whether the
  request created the post: use it for code that should not run for a save
  from PHP, such as an import.

| | `PostTypes.afterSave(Task)` | `PostTypes.saved(Task)` | `PostTypes.restSaved(Task)` |
| --- | --- | --- | --- |
| WordPress action | `wp_after_insert_post`, for posts of `task_board_task` only | `save_post_task_board_task` | `rest_after_insert_task_board_task` |
| Runs for | every save: `wp_insert_post`, `wp_update_post` and `wp_publish_post` from PHP (an import, the classic editor, Quick Edit, bulk edit, a scheduled post when it is published, moving a post to the trash and restoring it), the REST API, the block editor; a draft too, and an autosave by the author of an unlocked draft | the same saves, and also a REST save that then fails on its terms or meta, and a `wp_insert_post` call with `$fire_after_hooks` false after which the caller does not run `wp_after_insert_post` | a create or update through the REST posts endpoint only, which the block editor uses to save; not `wp_insert_post` or `wp_update_post` from PHP, and not the block editor's autosaves, which go to the `/autosaves` endpoint |
| When, in a REST save | last, after WordPress has written the request's terms and meta, after `restSaved` | before WordPress writes the request's terms and meta, so the callback reads the old ones | after it has written them, so the callback reads the new ones |
| WordPress passes | `$post_id`, `WP_Post $post`, `bool $update`, `null\|WP_Post $post_before`, for a save of any post type | `$post_id`, `WP_Post $post`, `bool $update` | `WP_Post $post`, `WP_REST_Request $request`, `bool $creating` |
| The callback takes | `()`, `(postId:Int)` or `(postId:Int, update:Bool)` | `(postId:Int)` or `(postId:Int, update:Bool)` | `(postId:Int)` or `(postId:Int, creating:Bool)` |

The test below saves through the REST API and with `wp_insert_post` and
`wp_update_post`; the other cases in the table (the classic editor, Quick
Edit, bulk edit, `wp_publish_post`, the trash, autosaves) are from
WordPress's code, not tested here.

Add New, in the block editor and the classic editor, creates an auto-draft
at once: `afterSave` and `saved` run then with `update` false, and the
editor's first save is an update (`update` true, `creating` false). So
`update` does not tell a first publish from another save, and nor does the
post's `status` after the save, which is the same for an update of a
published post. `CoreHooks.transitionPostStatus` does: it passes the new and
the old status and the post, in a save of the block editor before WordPress
has written the new terms and meta (see [Posts that a hook passes](#posts-that-a-hook-passes-hookpost)).

All three take the post ID as an `Int`, as `PostTypes.saved` always has, so
a callback of any of them reads the post the same way, with
`Posts.find(Task, postId)`, which reads as the current user: in `afterSave`
and `saved` it gives null for an auto-draft, a trashed post, or a draft
saved by cron or WP-CLI, so handle null. The flags follow WordPress, and mean
the opposite: `update` is true for an update, `creating` true for a create.

WordPress fires `wp_after_insert_post` for every post type, so the generated
adapter of an `afterSave` callback receives the `WP_Post` (`accepted_args` 2
without the flag, 3 with it) and returns at once, without a report, for a
post of another type, such as a core post, a revision (which WordPress saves
on the same action during an update) or an autosave that is not the author's
own unlocked draft, which is a revision too. The
callback cannot take the post before the save, which WordPress passes as a
`WP_Post` or null; `CoreHooks.postUpdated` passes an update's post before and
after, as two `HookPost`s. To compare
with the meta that a REST update replaces, read it in `saved`, which runs
before the request writes it.

The generated adapters of `saved` and `restSaved` receive every argument
WordPress passes up to the last one the callback takes (`accepted_args` 3
for a callback with the flag), pass the callback the ones it takes, and leave
out the `WP_Post` of `save_post_<type>` and the request of
`rest_after_insert_<type>`. For `restSaved` the adapter passes the
`WP_Post`'s ID, after checking that WordPress passed a `WP_Post` whose ID is
an int from 1 to 2147483647 (`get_post()` makes it an int; a `WP_Post` that
other code built from a database row, with a string ID, is refused). A call
with values of other types runs no callback and reports through
`_doing_it_wrong()`, as for any hook; for `afterSave`, that includes a value
other than a `WP_Post` where WordPress passes the post.
`PostTypes.afterSave(Post)` runs for core's posts, `PostTypes.saved(Post)` is
core's `save_post_post`, and `PostTypes.restSaved(Post)` its
`rest_after_insert_post`.

Traps, from WordPress's code, not tested here:

- `saved` runs twice in one block-editor save when the edit screen has
  classic meta boxes, because the editor posts them to `post.php` after its
  REST save; `afterSave` does too, because that second save is an update.
- When a REST save fails after WordPress has written the post, such as on a
  term or meta value it refuses, the request answers with the error: `saved`
  has run, and `restSaved` and `afterSave` do not.
- An autosave of anything but its author's own unlocked draft is a
  revision, which runs `save_post_revision`, not `saved`, and not
  `afterSave`.
- Code that calls `wp_insert_post` with `$fire_after_hooks` false must call
  `wp_after_insert_post` itself, as the REST API and Add New do; otherwise
  `afterSave` does not run for that save.

All three are actions, so `Hook.filter` refuses them (`WPHX7101`). A parameter
of another type is a compile error, as for any hook contract (`WPHX7036`),
and so is a third parameter: a callback of `PostTypes.afterSave(Task)` takes
at most 2 parameters, `(postId:Int, update:Bool)` (`WPHX7033`). Naming the
flag after another action's flag, `creating` on `afterSave` or `saved`, or
`update` on `restSaved`, is the error `WPHX7123`, because the two mean the
opposite. Outside `Hook.action` each is a compile error (`WPHX7025`). One
adapter serves each callback, so one method cannot be registered on two of
them, on `afterSave` of two post types, on `afterSave` and
`CoreHooks.wpAfterInsertPost`, or on `afterSave` and as a lifecycle
callback, which WordPress calls without the post: the error `WPHX7122`
suggests a second method that calls the first, with the flag inverted
between `update` and `creating`. A class that `postTypes` does not declare
is `WPHX7980`. The plan summary that `wphx build` publishes
(`.wphx/plugin-plan.json`) shows each registration's `postType`.

`scripts/scaffold/test-plugin-content.py` registers, on a task type, one
callback that counts the saves of a request, one on `saved` with the update
flag, one on `restSaved` with the creating flag, and two on `afterSave`, one
that takes nothing and counts its runs at priority 9 and one with the update
flag, which read the task's due date and topics with `Posts.find` and
`Terms.forPost`; one on `afterSave(Post)` for core's posts; and one on
`CoreHooks.wpAfterInsertPost`, which counts the action's runs for every post
type. Each shows what it saw in the title. In WordPress 7.0 it checks that
the flag callbacks are registered with `accepted_args` 3, the `afterSave`
callback without parameters with 2 and the `CoreHooks` one with 1, all on
`wp_after_insert_post` and none on a per-type action, and that the published
plan summary shows the post types; that when a contributor
creates a task through the REST API, `saved` sees `update` false and no due
date yet, `restSaved` sees `creating` true, the due date and the topic that
the request wrote, and `afterSave` runs once with `update` false and the same
due date and topic; that an editor's update shows `update` true with the old
due date in `saved`, and `creating` false and `update` true with the new one
in `restSaved` and `afterSave`; that a task created and updated with
`wp_insert_post` and `wp_update_post` from PHP runs `saved` and `afterSave`
once each (false, then true), with the meta that `meta_input` wrote before
them, and not `restSaved`; that the auto-draft that Add New creates
(`get_default_post_to_edit`) runs `saved` and `afterSave` with `update`
false, where `Posts.find` gives null; that a core post created through the
REST API and from PHP runs the post's callback and not the task's; and that a
REST update of a core post, which saves a revision on `wp_after_insert_post`
first, runs the `CoreHooks` callback twice and the post's callback once, with
`update` true. It also refuses rewritten plans that change the contract of
`restSaved`, give a callback a flag of the wrong type or a parameter too
many, register a `saved` callback on `restSaved` as well, give `afterSave` a
post type that is not the plugin's, `post` or `page`, put a post type on
another hook, drop the post type, turn the registration into a filter,
register one `afterSave` callback for two post types or as the activation
callback, or put the type `PostOfType` in a contract.
`packages/cli/scripts/test-project-api.py` checks the compile errors and the
warning by line and text, the plan of a fixture with all four forms and a
`CoreHooks.wpAfterInsertPost` registration on the same action, and
the generated adapters against a reviewed copy and against stand-ins on PHP
7.4 and 8.4: the `WP_Post` that `save_post_<type>` passes is not looked at;
`restSaved` refuses a plain object, an ID that is a string, 0 or beyond
Haxe's `Int`, and an int where the `WP_Post` belongs; and `afterSave` runs
its callback for a post of its type, skips a core post and a revision without
a report, and reports a plain object, a text flag and a missing `WP_Post`.
`packages/cli/scripts/test-editor-entry.py` checks that a sidebar with
`postTypes: [Post, Product, Coupon]` is registered for `post`,
`shop_product` and `shop_coupon_code` (the `name` of `Coupon`'s
`PostTypes.of`),
and `packages/cli/scripts/test-display-requests.py` hovers over `Post` in a
taxonomy and over the callback of `PostTypes.saved`.

## Functions of WordPress and of other plugins

Where the project API has no call for something, declare the PHP function in an
extern class, and call it from there. Keep each extern private, beside one Haxe
class that the rest of your code uses:

```haxe
package corner.shop;

@:phpGlobal private extern class Native {
	static function corner_shop_price(product:String):Null<Int>;
	static function delete_transient(name:String):Bool;
}

final class CornerShop {
	public static function price(product:String):Null<Int> {
		return Native.corner_shop_price(product);
	}
}
```

Before it publishes, wphx looks up each PHP function, class and static method
that the compiled code uses. It knows those of PHP and of WordPress 7.0. For another
plugin, name the PHP files that declare the others:

```haxe
public static final definition = WordPress.plugin({
	externPhp: ["../corner-shop/corner-shop.php"],
	hooks: [Hook.filter(CornerShop.priceFilter, Offers.reduce)]
});
```

- **A path** starts at the project root, the folder of `wordpress-hx.json`,
  and may lead out of the project with `../`. It names a `.php` file: a file
  of the other plugin, or its stubs, such as those that many plugins publish
  for PHPStan. A path that is no such file is a compile error
  ([`WPHX7068`](#wphx7068)), and so is one in the wrong letter case
  ([`WPHX7064`](#wphx7064)).
- **wphx only reads the files.** It does not run them, load the files that
  they include, or put them in the plugin's ZIP. Name each file that declares
  something you use. They may need a newer PHP than your plugin does, up to the
  version of the `php` on your computer.
- **A name that no file declares** stops `wphx build` and `wphx check` with
  `WPHX3404`, which says which Haxe class uses it. That is a misspelt name, or
  a function that a new version of the other plugin no longer has. A file with
  a PHP syntax error stops them with `WPHX3400`.
- **`wphx dev`** publishes first and checks after, as for all generated PHP,
  so there `WPHX3404` is a warning. It checks again when you save one of the
  files.

What this check does not do:

- It does not compare your signature with the PHP: what the function takes and
  returns, null included, is what you declared.
- It does not look up a constant, or a method of an object.
- It says nothing about the site. When the other plugin is not active there,
  the call is a PHP error. To be safe, let the other plugin call you: a
  callback on one of its hooks ([declared hooks](#declared-hooks))
  does not run without it.

`packages/cli/scripts/test-extern-php.py` checks these cases.

### Add Haxe to a plugin that you have

You do not have to rewrite a plugin to write its next feature in Haxe. Keep the
wphx project in a folder of its own, copy the plugin that `wphx build` writes
into your plugin, and load it from your main file:

```php
require_once __DIR__ . '/includes/offers/corner-shop.php';
```

WordPress activates, updates and deletes only your plugin. So your plugin passes
the activation and the deactivation on, starts the part once after an update,
and loads the part's `uninstall.php` from its own. Put the part two folders
down, as above: one folder down, WordPress could take its file for the main file
of your plugin after an upload. Your plugin's header must require what the part
does, WordPress 7.0 and PHP 7.4.

[Add Haxe to an existing plugin](../../examples/existing-plugin/README.md) is a
complete example, with the few lines of PHP for each of these, and the names
that a part takes.
`scripts/examples/test-existing-plugin.py` checks it in WordPress 7.0.

## Activation, deactivation and uninstall

A plugin names what WordPress calls when a site owner activates, deactivates
or deletes it, with method references in `WordPress.plugin`. A plugin with
settings also cleans up after itself without any of them:

```haxe
WordPress.plugin({
    settings: [SettingsPage.of(CardSettings)],
    onActivate: Setup.activate,
    onDeactivate: Setup.deactivate,
    onUninstall: Setup.cleanup
});

final class Setup {
    public static function activate(networkWide:Bool, settings:CardSettings):Void { /* ... */ }
    public static function deactivate():Void { /* ... */ }
    public static function cleanup():Void { /* ... */ }
}
```

### Uninstall

When a site owner deletes a plugin with settings (the Delete link of the
Plugins screen, which calls `delete_plugins()`), WordPress includes the
plugin's generated `uninstall.php` before it deletes the files. That file
deletes every option of the plugin's settings with `delete_option`:

- **Exactly the plugin's options.** It deletes the option names of the
  plan. Each starts with the plugin's option prefix and is none of the
  options WordPress 7.0 uses as far as the check knows them: a name that its
  source names literally (`project-api/wordpresshx/plan/CoreOptions.hx`,
  generated from the pinned image by `scripts/wordpress-options/generate.sh`,
  which `scripts/lifecycle/test-wordpress.sh` runs with `--check`), one it
  reads through a property, or one it builds with a known prefix or suffix
  (`PluginPlanRules.coreOption`; case does not matter). A name that core
  builds another way, or that a later WordPress adds, is not covered. The
  macro and the plan reader both check every name, the private compile
  compares the plan's settings with the source ([`WPHX7005`](#wphx7005)), so a rewritten
  plan cannot add a name, and the emitter checks again before it writes the
  file. It never deletes every option that starts with the prefix: a plugin
  whose slug extends this one's, such as `recipe-cards-pro` for
  `recipe-cards`, stores options with the same `recipe_cards_` prefix. Such
  a name gets into the list only from the source, through a field such as
  `proLicense` or an explicit `@:option`; WordPress cannot tell two plugins'
  options of one name apart.
- **On every site of a network.** WordPress runs the file once, from the
  network admin, and the plugin's files serve every site of every network.
  The file reads the site IDs of all networks 100 at a time, switches to each
  site, cleans up, and switches back with `restore_current_blog()`, also when
  a callback throws.
- **Not the data of another active copy.** A site can hold the plugin twice,
  for example after an upload of a ZIP whose folder has another name.
  WordPress activates only one of the two, and both have the same options. So
  the file first looks for an installed plugin with the same main file name in
  another folder. Where that copy is active, deleting the unused one deletes
  no option and does not run `onUninstall`. On a network this holds for each
  site by itself, but when the copy is active on the main site or for the
  whole network, every site keeps its data.
- **Not as one transaction.** An exception from `onUninstall` on site 2 of 3
  stops the uninstall: site 1 is clean, sites 2 and 3 keep their data, the
  current site is restored, and WordPress keeps the plugin's files and shows
  the error. Deleting the plugin again runs `onUninstall` on site 1 again. A
  very large network can stop the same way at PHP's `max_execution_time`. So
  `onUninstall` must be idempotent: running it again on a site it already
  cleaned must succeed.
- **`keepDataOnUninstall: true`** keeps the options, for example so that a
  site owner who reinstalls the plugin finds the settings again.

The file is `uninstall.php`, not a callback registered with
`register_uninstall_hook`. WordPress recommends the file
(`wp-includes/plugin.php`): it includes it without loading the plugin, it
works for a plugin that was never activated, and it stores nothing in the
`uninstall_plugins` option. An uninstall hook would make WordPress include
the main plugin file, which registers every hook of a plugin whose files are
about to be deleted.

`onUninstall` names a public static `() -> Void` method for the plugin's
other data, such as the options its own code stores. `uninstall.php` calls
it once on each site, before that site's settings options are deleted. It
runs in the plugin's Haxe runtime: `uninstall.php` starts the runtime with
`includes/runtime.php`, the same file the loader uses, which registers none
of the plugin's hooks and keeps the [site requirements](#site-requirements-mbstring-and-utf-8)
check and the [error handling](#php-error-handling) of the loader. That
check runs once per request, when `uninstall.php` starts, on the site
WordPress runs it from: on a network, the main site, whose `blog_charset`
decides for every site. Where the runtime cannot start, the options are
still deleted on every site, the method is skipped on every site, and PHP's
error log gets a `WPHX5207` line that names it. Where it can start, the
method runs on every site, also on a site whose own charset is not UTF-8.
An exception it throws stops the uninstall (see above).

### Activation and deactivation

`onActivate` and `onDeactivate` name public static methods that return
`Void`. Each takes nothing, or the one `Bool` that WordPress passes
(`networkWide` for activation, `networkDeactivating` for deactivation), then
optionally settings classes of the plugin, as a
[hook callback](#settings-in-hooks-routes-and-render-functions) does. They
run in the plugin's Haxe runtime. The generated main plugin file registers
them with `register_activation_hook` and `register_deactivation_hook` after
the loader has started the runtime; when it cannot start, the loader's own
activation callback refuses the activation with the reason.

WordPress decides when they run:

- **After `init`.** WordPress activates a plugin in a request that has
  already fired `init` and the other early hooks, so the plugin's own
  callbacks on them do not run in that request.
- **No output.** Anything the method prints makes WordPress report "The
  plugin generated unexpected output". An exception it throws is a fatal
  error, and the plugin stays inactive.
- **Not always.** WordPress skips both callbacks for a silent activation or
  deactivation, and a plugin that another plugin or a script adds to the
  active plugins option directly is never activated. Code that every site
  needs must not rely on the activation callback alone.
- **Once per network.** Activated or deactivated for a whole network, the
  method gets `true` and runs once, on the main site, not on each site; a
  site created later never gets it.

### What is checked

The stock typing compile fails at the method reference when a lifecycle
callback:

- is not a public static method of a project class, or is in the markup
  package (which prints server HXX) or the editor package (which compiles to
  the browser);
- returns a value;
- takes an argument that is not the `Bool` WordPress passes, or more than
  one before its settings classes; or, for `onUninstall`, takes any
  parameter;
- would share a PHP adapter method name with another callback.

`keepDataOnUninstall` must be the literal `true` or `false`, and `true`
needs settings to keep. The plan reader checks the lifecycle again; the
private stock compile checks each callback's signature against the plan,
and the plan's settings, whose options `uninstall.php` deletes, against the
source ([`WPHX7005`](#wphx7005)).

`packages/cli/scripts/test-project-api.py` checks the recorded plan, nine
compile errors, and the generated `uninstall.php` against a hand-written copy
and recording stand-ins for WordPress: one site, a network of 201 sites
(three pages of site IDs), a callback that throws on the third site, a site
where the runtime cannot start, a plugin that keeps its data, and another
copy that is active on every site or on one.
`scripts/lifecycle/test-wordpress.sh` builds a probe plugin and checks it in
WordPress 7.0: activation and deactivation run once each with what WordPress
passes and the stored settings; deleting the plugin removes its settings
options and, through `onUninstall`, its own option, and keeps an option of a
plugin with the same prefix and the site title; on a site whose charset is
not UTF-8 the options are deleted and the callback is skipped with its log
lines; deleting an unused copy keeps everything that the active plugin
stored; and on a subdirectory network of three sites, network activation runs
once on the main site, deleting an unused copy keeps the data of the one site
where the plugin is active, and deleting the plugin cleans every site in order.
`scripts/examples/test-first-vertical.sh` checks that deleting Recipe Cards
removes its two options and keeps the other plugin's.

Limits: no versioned upgrade routines (`wordpresshx-khj.1.55`); plugin code
cannot write options, schedule cron events or add roles through a typed API,
so lifecycle callbacks call their own externs for that, and options that
plugin code stores outside its settings are deleted only by `onUninstall`
(`wordpresshx-khj.1.56`); the site owner cannot choose whether deleting the
plugin keeps its data (`wordpresshx-khj.1.57`); must-use plugins are not
built; and the private compile checks the callbacks' signatures, not which
option each one is for, so a plan rewritten to swap `onActivate` and
`onDeactivate` or to flip `keepDataOnUninstall` is not refused. A failed
`onUninstall` leaves the later sites of a network uncleaned until the
plugin is deleted again.

## Translations: `tr` and `trn`

Display text of a plugin or a theme is in the site's language when it goes
through `wordpresshx.I18n.tr` or `trn`, with the project's slug as the text
domain. A theme translates the text of its markup functions this way
([Translations in a theme](#translations-in-a-theme)):

```haxe
import wordpresshx.I18n.*; // tr and trn; also in markup/import.hx and editor/import.hx

// markup/RecipeCard.hx and markup/SettingsIntro.hx, compiled by reflaxe.php
<p class="recipe-card__time">{trn(recipe.minutes, 'Ready in ${recipe.minutes} minute', 'Ready in ${recipe.minutes} minutes')}</p>
<p class="recipe-card__tag">{tr("Vegetarian")}</p>
<strong><if {settings.showTime}>{tr("yes", {comment: "whether cards show the cooking time"})}<else>{tr("no")}</if></strong>

// Kitchen.hx, compiled by stock Haxe
return tr('$title (${recipe.meta.minutes} min)', {context: "post title"});

// editor/CardEditor.hx, the block's edit view, compiled to JavaScript by Genes
<p>{tr("The card shows the recipe that you choose.")}</p>
```

The generated PHP is the ordinary WordPress call, with the literal English
text, so `wp i18n make-pot` and WordPress.org's translation import find every
string:

```php
'<p class="recipe-card__time">' . \esc_html(
	\sprintf(
		/* translators: %1$d: minutes */
		\_n( 'Ready in %1$d minute', 'Ready in %1$d minutes', $recipe['minutes'], 'recipe-cards' ),
		(string) $recipe['minutes']
	)
) . '</p>'
'<p class="recipe-card__tag">' . \esc_html( \__( 'Vegetarian', 'recipe-cards' ) ) . '</p>'
( $settings['showTime'] ? \esc_html(
	/* translators: whether cards show the cooking time */
	\__( 'yes', 'recipe-cards' )
) : \esc_html( \__( 'no', 'recipe-cards' ) ) )
\sprintf(\_x("%1\$s (%2\$d min)", "post title", "recipe-cards"), $title, Std::string($recipe->meta->minutes))
```

In the editor package `tr` and `trn` write `@wordpress/i18n`'s functions, and
the built editor script keeps them, as webpack writes an imported function:

```js
(0,o.__)("The card shows the recipe that you choose.","recipe-cards")
(0,o._n)("Ready in %1$d minute","Ready in %1$d minutes",r.minutes,"recipe-cards")
```

- **Text.** The text is a string literal. In a single-quoted string, `$name`
  and `${a.b}` (a name or a chain of field reads) are values; each becomes a
  numbered placeholder in the order of its first appearance (`%1$s` for a
  `String`, `%1$d` for an `Int`), a value named twice keeps its number, and
  `$$` is a `$`. A text with values goes through `sprintf`, so a `%` in it is
  written `%%` in the message; a text without values is passed as it is.
- **`trn(count, singular, plural)`** writes `_n` (or `_nx`): WordPress picks
  the form for the site's language. The placeholders are numbered across both
  forms. The count is an `Int` and need not appear in the text.
- **Options.** `context`, a literal that tells translators which meaning a
  short text has (`_x`, `_nx`); `comment`, a literal for translators.
- **Translator comments.** In the markup package, a `/* translators: ... */`
  comment stands on its own line, with the gettext call on the next: the
  `comment`, or for a text with values, as WordPress's coding standards
  require (the PHP quality gate refuses the plugin otherwise), each
  placeholder and the name of its value (the last field of `${a.b}`).
  `make-pot` gives a comment to every call on its own line and the next, and
  server HXX prints a template on one line, so reflaxe.php keeps every
  other call at least two lines after a comment: the call that holds a
  commented value puts one argument on each line. Stock Haxe cannot print a
  comment, so in other plugin code the `comment` is not in the PHP, and
  `make-pot` warns about each text with values (`wordpresshx-khj.1.54`).
  The editor package prints no comment yet: that needs Genes' typed leading
  comment, which is under review upstream (`wordpresshx-khj.1.70`). Until
  then `make-pot` warns about
  each editor text with values whose message has no comment elsewhere (a
  message that PHP also uses, such as the cooking time, takes PHP's
  comment).
- **The editor package.** `tr` and `trn` write `__`, `_x`, `_n` or `_nx`
  from `@wordpress/i18n`, and its `sprintf` for a text with values, so the
  editor script depends on `wp-i18n`. WordPress gives the script its
  translations from the plugin's JSON files: a block's script through
  block.json's `textdomain` (always the slug, whatever the block's
  namespace), and the editor entries' script
  (sidebars, stores, `onLoad`) through the generated
  `wp_set_script_translations`. `wp i18n make-json` writes one JSON file for
  each script, named after the md5 of its path in the plugin
  (`editor/editor.js`, `editor/extensions.js`). In the editor package a field
  initializer may call `tr`: WordPress prints the script's translations
  (`setLocaleData`) before the script, so they are there when it runs, unlike
  PHP's translations, which load on first use. A static block's save view, and the
  save of a `Blocks.deprecated` entry, must not translate (`tr`, `trn` or
  `__`): the editor stores the saved HTML in the post, and WordPress checks a
  block by saving it again, so another language, or a later language pack,
  would make the block invalid; store the text in an attribute, or use a
  dynamic block, which translates on the server. This check (`WPHX7864`)
  covers the save function's own body, the functions written inside it and
  the initializers of the static fields it reads
  (`static final LABEL = tr("…")`); a translation in a function that the save
  view calls is refused by the save view check (`WPX6122`).
- **Escaping depends on where the text is printed.** The result is a
  `String`. Server HXX escapes every value it prints, so a translation that
  holds `<b>` or `&` shows them as text there, and so does the generated
  settings page; in the editor, React prints it as text. A filter callback's result is printed the way WordPress
  prints that filter's value: core prints `the_title` as it is, so a
  translation's HTML in `Kitchen.labelRecipe`'s suffix would be HTML, as it
  would be in core's own "Private: %s". A REST answer sends the text as
  JSON.
- **Settings pages.** Their text is translatable without any code: the page
  title (`__()`, which the page prints through `esc_html`), the menu title
  and each field label (`esc_html__()`, because WordPress prints them as they
  are), and the report of a value of the wrong type
  (`esc_html( sprintf( __( ... ) ) )`).
- **Where no WordPress runs**, as in `wphx test`, on each of its targets,
  `tr` and `trn` give the English text with its values, and the English
  plural (the singular for a count of 1).
- **Translations** come from translators: `wp i18n make-pot` on the built
  plugin gives the template, and WordPress loads a plugin's `.mo` and JSON
  files from `wp-content/languages/plugins/`, where WordPress.org language
  packs put them, without `load_plugin_textdomain`. The plugin header names
  the slug as its `Text Domain`. A theme's come from
  `wp-content/languages/themes/` in the same way.
- **Two `make-pot` warnings to expect.** `make-pot` warns that a `_n`
  singular without the count's placeholder is "needed for some languages";
  `trn` allows that singular, so the warning names a real choice the author
  made. And it warns about a text with values without a `translators:`
  comment: in plugin code that stock Haxe compiles, and for now in the
  editor package.

These are compile errors at the call: a text that is not a literal, is
empty, holds only values, or holds a control character; a `printf`
conversion written by hand, such as `%s`, `%1$d`, `%5s`, `%-3d` or `%.2f`
(write a value); a `${...}` that is not a name or a chain of field reads; a
value that is not a `String` or an `Int` (format a `Float` as a `String`
first, choosing its digits), or that may be null (`Null<T>`: null prints as
"null" on the Haxe interpreter but as nothing in PHP); a value that is HTML
or a URL, such as a theme template's `content`, `pagination` or `link`,
which server HXX would print as text inside the translation, so it goes in
the markup next to the text (`WPHX7865`); more than four
values; an option that is not a literal, another option, or a `comment`
that would end the PHP comment; a `trn` count that is not an `Int`, or may
be null; a call in a field initializer (static, instance, or a function
written in one) or in `__init__`, which can run when its class loads,
before WordPress may load translations (WordPress 7.0 reports that loading
them "was triggered too early"), in PHP only; and, in the editor package, a
translation in a static block's save view or a `Blocks.deprecated` save. A
call reachable from a hook that fires before `after_setup_theme`, such as
`plugins_loaded`, is not refused (`wordpresshx-khj.1.61`).

`packages/cli/scripts/test-project-api.py` checks those errors, runs `tr`
and `trn` on the Haxe interpreter against a hand-written output, and
compiles a `tr` call to JavaScript, which writes `__` with the text and the
slug. `scripts/examples/test-first-vertical.sh` builds Recipe Cards, whose
blocks, settings intro, filters and card edit view use `tr` and `trn`,
and runs `wp i18n make-pot` (WP-CLI 2.12.0, pinned in
`docker/images.lock.json`) on the plugin: it must find exactly the
hand-written list of messages, in both PHP lanes, the generated code of the
settings, the post type and the taxonomy, and both editor scripts, the expected
`translators:` comments, and none on "Vegetarian" and "no", which follow a
commented text in the same template. It then gives a hand-written German translation
(`scripts/examples/recipe-cards-de_DE.po`) the plugin's references with
`wp i18n update-po`, compiles it with `make-mo` and, for the editor scripts,
`make-json`, installs them where language packs go, sets the site language
to German, and checks the card
(the singular "Fertig in 1 Minute"), a recipe's title, the settings page's
title, menu entry, labels and intro, the names of the post type and the taxonomy
in the menu, that `<b>` and `&` in the translations
show as text, and that WordPress reports no translation loaded too early: a
must-use plugin records each `_doing_it_wrong` report, which WordPress makes
whether `WP_DEBUG` is on or not, and the check first sees it record a
too-early load it causes on purpose. In Playwright it then opens a card in
the block editor, whose edit view reads "Fertig in 1 Minute" and shows the
translation `Rezept <b>&</b> Karte wählen` as text in its list, and the recipe
itself, whose panel of fields is in German. `scripts/examples/test-editor-examples.sh` does the same for the
editor-sidebar example's script, `editor/extensions.js`: `make-pot` finds
the sidebar's title and `Runway`'s texts, and a German administrator sees
the sidebar's panel in German, with `<b>` and `&` shown as text.

Limits: the editor package writes no `translators:` comment yet (it needs
Genes' typed leading comment, under review upstream; `wordpresshx-khj.1.70`); there is no `.pot` or
JSON file written by `wphx` (use `wp i18n make-pot` and `make-json`,
`wordpresshx-khj.1.53`); markup inside a translation
(`createInterpolateElement`) is not supported;
the check skips block.json's title and description, because `make-pot`
needs the network for them (`wordpresshx-khj.1.67`);
translations bundled in the plugin are not loaded (`wordpresshx-khj.1.59`);
`tr` reachable from a callback of a hook that fires before
`after_setup_theme` is not refused (`wordpresshx-khj.1.61`); a translation
that names a placeholder the text does not have makes PHP 8's `sprintf`
throw; and the message text is refused at compile time only for control
characters, not checked for wording.

The keyed message catalog of SDK-055 (`wordpress.hx.i18n`, `TypedI18n`,
`Wp70I18nProfile`) is superseded for project authors by `tr` and `trn`.

## Reading WordPress from plugin code: `wordpresshx.api`

Hook callbacks, route handlers and settings sanitizers can read posts, pages
and the site's name from WordPress through `wordpresshx.api`. Its signatures
use only Haxe types, so no PHP value reaches plugin code:

```haxe
import wordpresshx.api.*;

typedef LatestPosts = {
    final site:String;
    final posts:Array<Post>;
}

// GET /my-blog/v1/latest: the site title and the five newest published blog posts.
public static function latest():LatestPosts {
    return {site: SiteInfo.name(), posts: Posts.list(Post, {perPage: 5})}; // published by default, newest first
}

// GET /my-blog/v1/posts/<id>: the blog post or the page, or 404 when it is null.
public static function post(id:Int):Null<Post> {
    return Posts.find(Post, id) ?? Posts.find(Page, id);
}
```

A route answers a `Post` as a JSON object with its `type` and `status` as
their WordPress names and its `date` as text in UTC, such as
`{"id":12,"type":"post","status":"publish",
"title":"Pancake basics","slug":"pancake-basics",
"link":"https://example.org/pancake-basics/","date":"2026-01-05T10:00:00Z",
"authorId":3,"parentId":0,"menuOrder":0,"modified":"2026-01-06T08:30:00Z"}`; see [REST routes](#rest-routes).
A `Public` route that answers a `Post` publishes the author's user ID, as core REST does. Answer a record of your own to
leave it out.

| Function | Returns |
| --- | --- |
| `Posts.list(Post, ?options)`, `Posts.list(Page, ?options)` | `Array<Post>`, newest first. The [options](#the-plugins-post-types-postsfind-postslist-and-termsforpost) have a `status` (`Publish`, `Future`, `Draft`, `Pending` or `Private`; default `Publish`), `perPage` (1 to 100; default 10; a smaller value reads 1 and a larger one 100) and others. |
| `Posts.find(Post, id)`, `Posts.find(Page, id)` | `Null<Post>` |
| `SiteInfo.name()`, `SiteInfo.description()` | `String`: the site title and the tagline (options `blogname` and `blogdescription`). |

A `Post` has `id:Int`, `type:PostType`, `status:PostStatus`, `title:String`,
`slug:String`, `link:String` (`get_permalink`), `date:PostDate`
([dates](#the-date-of-a-post-postdate)), `authorId:Int`, `parentId:Int`, `menuOrder:Int` (each `0` for none) and
`modified:PostDate`, the last save. A draft, a pending and a
scheduled post have the plain link `?p=12`, or `?page_id=12` for a page, which opens only for a user who may
read the post, and so does a private post for anyone else. In a callback of
`plugins_loaded` the link is `""`, since WordPress cannot make one before its
action `setup_theme`. These are compile errors at the argument: a string where a
post type is expected, a `perPage` that is not an `Int`, an unknown option
such as `limit`, and a `String` id. `PostType` and `PostStatus` do not
convert to `String` by themselves, so `post.status == "publised"` is a compile
error too; compare with `PostStatus.Publish`, and call `toString()` for the
WordPress name. A REST answer sends them as their WordPress names without
`toString()`.

What WordPress may return, and what plugin code gets:

- **Only published posts reach every visitor**, and none of a type with
  [`hiddenFromVisitors`](#posts-that-visitors-cannot-see). A post whose status is not
  `publish` is returned only when the current user may read it, by
  `current_user_can('read_post', $id)`. For one post that is what the core
  REST posts endpoint decides. For a list, core refuses a non-published
  status with a 400 to a user without `edit_posts`; `Posts.list` instead
  returns that user the posts they may read, which for a visitor is none.
  In a cron job or a WP-CLI command the current user is usually user 0, so
  only published posts are returned there; code that must find others has
  [reads that ask no permission](#code-without-a-user-an-import). A
  password-protected post returns its title and slug, as core REST does, and
  no read of a post returns
  [its content](#the-content-of-a-post-storedcontent-and-renderedcontent).
- **A full page for other statuses.** A query for a status other than
  `Publish` passes WP_Query's `perm` argument: `editable` for drafts, pending
  and scheduled posts, so another author's post is kept only for a user who
  can edit others' posts, and `readable` for private posts, so another
  author's private post is kept only for a user who can read private posts.
  The database then returns only posts the user may read, and `perPage` counts
  them: an author asking for two drafts gets their own two, not two newer
  drafts by others that the read check would drop. The same holds for a list of
  [several statuses](#several-statuses). A filter can still remove
  posts after the query, so a list can have fewer than `perPage` posts.
- **Only the types and statuses the API lists.** `get_post()` returns any
  post: attachments, revisions, menu items, reusable blocks, templates,
  custom post types, trashed and auto-draft posts. `Posts` returns null (or
  skips the post) unless its type is in `PostType` and its status in
  `PostStatus`, and only then applies the read check.
- **The raw stored title.** `title` is `post_title` as stored, without the
  `the_title` filters. So a `the_title` filter that reads posts cannot call
  itself, and Recipe Cards' own title filter does not change what its routes
  return. WordPress treats a stored title as HTML: it filters it with KSES
  when a user without `unfiltered_html` saves it, and themes print the output
  of `the_title` without escaping. So a title that plugin code returns from a
  String-returning filter such as `the_title` is HTML to WordPress. A REST
  route sends it as JSON text, which a browser must escape before it shows
  it.
- **Values of the wrong type never pass.** A filter, the object cache or
  another plugin can make WordPress return a value of another type. A result
  of a query that is not an array reads as no posts. An item that is not a
  `WP_Post`, an `ID` that is not a PHP int from 1 to 2147483647, and a type or
  status outside the lists drop the post. A title, slug or option that is not
  a string reads as `""`, the rule that a plugin's own text setting follows;
  so does a property that other code unset, without a PHP warning.

How it is built. The public modules (`Posts`, `Post`, `PostDate`,
`PostType`, `PostStatus`, `SiteInfo`) name no PHP type, and each function has
one signature in every compile; only its body differs by target. The PHP code
lives in `wordpresshx.api._php`, which only the PHP target compiles. It calls
`WP_Query`, `get_post`, `get_option` and `current_user_can`. Each value they
return is an opaque `NativeValue`, and it is narrowed only by a PHP check
followed by a conversion whose PHP result has the target type: `is_string`
then `strval`; `is_int` then `intval` and the 32-bit range;
`Std.downcast(value, WpPost)`, which compiles to `instanceof \WP_Post`;
`get_object_vars` and `array_key_exists` for a post's properties; and a
`switch` over the closed set of `PostType` and `PostStatus` values. It is
written in Haxe without `Dynamic` or casts. Stock Haxe compiles it into the
plugin's private runtime, inside the plugin's private namespace, so two
plugins never share it, and a plugin that does not call the API gets none of
its classes.

The `wordpresshx` package belongs to the SDK. A project module in it is
refused with `WPHX3302` below every directory that a compile of the project
searches: each source and test root, and the project root, because Haxe also
searches its working directory and the typing compile runs in the project
root. The private PHP compile runs in an empty directory with absolute class
paths, so nothing in the project root reaches it. Other class paths that a
project adds itself, for example through a library, are not checked.

The markup package cannot call the API. reflaxe.php compiles the markup
package, and the API's PHP code is stock Haxe code. So the markup compile
refuses, with a positioned error at the markup code, an expression that
names a `wordpresshx.api` class, or that names a project class outside the
package that uses the API; that error names the class and its API use
instead of blaming it. A type annotation alone, or an inlined constant such
as `Posts.MAX_PER_PAGE`, passes this check, so a markup function may take a
`Post` or an `Array<Post>` as a parameter: a dynamic block's render function
or a settings intro gets one from a loader, a private-runtime function that
calls the API (see [Data from WordPress: loaders](#data-from-wordpress-loaders)).

Checked by `packages/cli/scripts/test-wordpress-api.py`:

- It compiles the public modules for the Haxe interpreter, where the `php`
  package is refused, and shows that a signature naming a PHP type fails
  there. It also compares the public types that Haxe's `-xml` writes for the
  target-less compile and for the PHP compile, so a declaration that only the
  PHP compile sees fails.
- It checks that its fixtures type in the target-less compile that `wphx`
  runs, including an entry class named `Site` that imports `SiteInfo`.
- It checks the compile errors above, and the markup refusal for a direct
  and an indirect use, by line, source text and message.
- It compiles a driver with the stock PHP target and a private prefix, as
  the private runtime is compiled, and runs it against stand-ins for the
  WordPress functions that return values of every wrong type, including posts
  with unset properties. It runs on the host's PHP and on PHP 7.4 and 8.4;
  the output and the calls, with each `perm`, are written by hand.

`scripts/scaffold/test-plugin-markup.py` checks the refusal in the real
reflaxe.php compile of a markup package: it is the first and only error.
`scripts/scaffold/test-plugin-production.py` refuses `wordpresshx/` modules in
`src/` and in the project root (`WPHX3302`).
`scripts/examples/test-first-vertical.py` checks the Recipe Cards routes in
WordPress 7.0, which read a post type of the plugin. It stores published, draft,
pending, scheduled, private and trashed recipes, a draft of an author, a blog
post and a page. It then checks the answers for a visitor, a subscriber, an
author, an administrator, and the administrator's cookies without a REST nonce,
which WordPress treats as a visitor. `benchmarks/measure-costs.py` compares
routes that read blog posts, pages and the site's name with hand-written PHP
there.

Limits: two site options, no comments, and of users only a post's author
(`with: [Author]`).
The plugin's own post types, their post meta and their terms have the reads
of the next section.

### The plugin's post types: `Posts.find`, `Posts.list` and `Terms.forPost`

`Posts.find` and `Posts.list` take the post type they read: a post type
class of [`postTypes`](#post-types-and-post-meta), or `Post` or `Page`.
`Terms.forPost`, and `term` of `Posts.list`, take a taxonomy class of
[`taxonomies`](#taxonomies) or, for a `Post`, `Category` or `Tag` of WordPress. The
post meta comes back as an instance of the post type class, so a field
reads with its own type:

```haxe
// GET /task-board/v1/tasks?page=2&topic=kitchen
public static function open(query:TaskQuery):TaskPage {
    final found = Posts.listWithTotal(Task, {
        page: query.page, perPage: 20, orderBy: Title, order: Asc,
        term: {taxonomy: Topic, slug: query.topic},  // a null slug: no topic filter
        meta: {done: false}                          // tasks with no stored `done` too: they read false
    });
    return {
        total: found.total, pages: found.pages,
        rows: [for (task in found.posts) {id: task.id, title: task.title, due: task.meta.due, link: task.link}]
    };
}
```

A dynamic block gets the rows from a [loader](#data-from-wordpress-loaders),
which returns records of `String`, `Int` and `Bool` fields:

```haxe
// load: Board.openTasks, render: OpenTasks.render(block:OpenTasksBlock, tasks:Array<TaskRow>)
typedef TaskRow = {final id:Int; final title:String; final due:String; final link:String;};

public static function openTasks(block:OpenTasksBlock):Array<TaskRow> {
    final tasks = Posts.list(Task, {perPage: block.count, meta: {done: false}});
    return [for (task in tasks) {id: task.id, title: task.title, due: task.meta.due, link: task.link}];
}
```

A loader's result is the rows themselves: a record that holds them beside
`total` would hold an `Array` in a record, which a loader result does not
take yet (`WPHX7503`), so a block that pages its list needs a route.

The same read written by hand in PHP is an argument array whose names
nothing checks, and a value read back per field, cast by hand:

```php
$query = new WP_Query( array(
    'post_type'      => 'task_board_task',
    'post_status'    => 'publish',
    'posts_per_page' => 20,
    'paged'          => $page,
    'orderby'        => array( 'title' => 'ASC', 'ID' => 'ASC' ),
    'tax_query'      => array( array( 'taxonomy' => 'task_board_topic', 'field' => 'slug', 'terms' => array( $topic ) ) ),
    'meta_query'     => array(
        'relation' => 'OR',
        array( 'key' => '_task_board_done', 'value' => array( '0', '' ), 'compare' => 'IN', 'type' => 'BINARY' ),
        array( 'key' => '_task_board_done', 'compare' => 'NOT EXISTS' ),
    ),
) );
foreach ( $query->posts as $post ) {
    $due      = (string) get_post_meta( $post->ID, '_task_board_due', true );       // an array stored by other code reads as "Array"
    $done     = (bool) get_post_meta( $post->ID, '_task_board_done', true );        // 'yes' reads as true
    $estimate = (int) get_post_meta( $post->ID, '_task_board_estimate', true );    // '042' reads as 42, 'many' as 0
    // ...
}
```

The typed read writes that array from names it checks while it compiles:
the post type name and the meta keys that `PostTypes.of` derives, the
taxonomy that `Taxonomies.of` attaches to this post type, and a value of the
field's type. A misspelt field, a taxonomy of another post type, a string
for a post type, or `"5"` for an `Int` field is a compile error at the line
that has it; a hand-written `meta_query` with a misspelt key silently
matches nothing. The filter for a field's default also matches the posts
that store nothing, which `get_post_meta` reads as the default, so a
`'value' => '0'` written by hand would leave them out. And a value that is
not in a form the field's type stores reads as the field's default, not as
whatever a cast makes of it.

| Call | Returns |
| --- | --- |
| `Posts.find(Task, id)` | `Null<PostOf<Task>>` |
| `Posts.find(Task, id, {with: [Author]})`, `Posts.list(Task, {with: [Author]})` | the same posts with their [author, excerpt or featured image](#the-author-excerpt-and-image-with) |
| `Posts.find(Post, id)`, `Posts.find(Page, id)` | `Null<Post>` |
| `Posts.find(Page, {slug: "about"})`, `Posts.find(Task, {meta: {due: day}})` | the same: the oldest post with this slug or this value of one meta field, of any status, that the user may read |
| `Posts.list(Task, ?options)` | `Array<PostOf<Task>>` |
| `Posts.list(Post, ?options)`, `Posts.list(Page, ?options)` | `Array<Post>` |
| `Posts.listAll(Task, ?options)`, and of `Post` or `Page` | the same arrays with [every post that matches](#every-post-of-a-list-listall), not a page of them |
| `Posts.listWithTotal(Task, ?options)`, and of `Post` or `Page` | `PostList<PostOf<Task>>` or `PostList<Post>`: `posts`, `total`, `pages`; [one query more](#the-total-of-a-list) |
| `Posts.findWithoutPermissionCheck(...)`, `Posts.listWithoutPermissionCheck(Task, {status: Draft})`, `Posts.listAllWithoutPermissionCheck(Task, {status: Draft})` | the same, [whoever may read the post](#code-without-a-user-an-import) |
| `Posts.editUrl(post)` | `String` for a loader's `ValidatedUrl` field, empty when the user cannot edit [this post](#a-link-to-edit-one-post) |
| `Posts.storedContent(post)`, `Posts.renderedContent(post)` | `Null<String>`, `Null<RenderedContent>`: [the content](#the-content-of-a-post-storedcontent-and-renderedcontent) of a `PostOf<Task>` or a `Post` |
| `Terms.forPost(Topic, post)` | `Null<Array<Term>>`; `post` is a `PostOf<Task>` or a `Post` |

`PostOf<Task>` has `id:Int`, `status:PostStatus`, `title:String` (the raw
stored title, as for `Post`), `slug:String`, `link:String`
(`get_permalink`), `date:PostDate` ([dates](#the-date-of-a-post-postdate)),
`authorId:Int`, `parentId:Int`, `menuOrder:Int` (each `0` for none), `modified:PostDate`
and `meta:Task`. A `Term` has `id`, `name`, `slug` and `parentId` (`0` without one).

A title and a term name are text that WordPress stores as HTML. WordPress
filters a term name with KSES on every save. It filters a title only when
the user may not post unfiltered HTML, such as an author or a contributor.
KSES stores `&` as `&amp;`. An editor's or an administrator's title is
stored as typed. So the topic "Fish & Chips" reads as `Fish &amp; Chips`.
The title "Jo's Fish & Chips" reads as `Jo's Fish &amp; Chips` when an
author saved it, and as `Jo's Fish & Chips` when an editor saved it.

- **Server HXX shows it correctly.** Server HXX escapes a `String` with
  WordPress's `esc_html` and `esc_attr`. These escape a bare `&`, and keep a
  character reference such as `&amp;` or `&#8217;` as it is. So both forms
  of the title print as `Jo&#039;s Fish &amp; Chips`, and a browser shows
  Jo's Fish & Chips. A tag in a title shows as text.
- **A route answers it as stored.** Core REST answers a term's `name` and a
  title's `raw` the same way. Core's `title.rendered` is the title after the
  `the_title` filters, such as `Jo&#8217;s Fish &amp; Chips`; the reads do
  not apply those filters. Browser code that shows the answer as text must
  decode the character references first, as the block editor does with
  `decodeEntities` from `@wordpress/html-entities`. Otherwise React shows
  `&amp;` as it is.
- **A comparison sees the stored form.** `term.name == "Fish & Chips"` is
  false for that topic. Compare slugs, which hold no character references.

`Posts.list` and `Posts.listWithTotal` take these options, and `Posts.listAll` takes them without `perPage` and `page`. Each is optional, a null value the same as
none: a null `slug` is no term filter and a null `meta` value no meta
filter. `author`, `parent`, `ids` and `exclude` are different: an ID or a list that can be null is a compile error, because a list
that you ask for one author's posts must not give the posts of everybody. Test the ID first: `if (query.author == null) return [];`. An empty `slug`, as `?topic=` or an "All" choice sends it, is no
term filter either:

| Option | WP_Query arguments |
| --- | --- |
| always | `post_type`, `orderby` with `ID` in the same direction after the order the options name, `ignore_sticky_posts => true`, `no_found_rows => true` (`false` for `listWithTotal`), `suppress_filters => false` |
| `status:PostStatus` (`Publish`), or a list such as `[Draft, Pending]` | `post_status`; for `Private`, `perm => 'readable'`, and for `Draft`, `Pending` and `Future`, `perm => 'editable'`; for a list, [a condition of its own](#several-statuses) |
| `perPage:Int` (10, from 1 to 100), `page:Int` (1, from 1) | `posts_per_page`, `paged` |
| `ids:Array<Int>`, the posts to give, [in this order](#posts-by-their-ids-and-without-some) | `post__in`, `orderby => 'post__in'` |
| `exclude:Array<Int>`, posts to leave out | `post__not_in`; with `ids`, they are taken out of `post__in` |
| `orderBy:PostOrderBy` (`Date`, `Modified`, `Title` or `MenuOrder`), `order:SortOrder` (`Desc` or `Asc`) | `orderby => array( 'date' \| 'modified' \| 'title' \| 'menu_order' => 'DESC' \| 'ASC', 'ID' => ... )` |
| `search:String` | `s` |
| `author:Int`, the ID of a user | `author`; for an ID below 1 the list is empty. WP_Query would list the posts of everybody for 0, and of everybody but that author for a negative ID |
| `parent:Int`, of a `Page` or a hierarchical post type; 0 for the posts at the top | `post_parent` |
| `with: [Author, RenderedExcerpt, FeaturedImage(Medium)]` | none: [what each post has besides its fields](#the-author-excerpt-and-image-with) |
| `term: {taxonomy: Topic, slug: s}` | `tax_query => array( array( 'taxonomy' => ..., 'field' => 'slug', 'terms' => array( s ) ) )` |
| `meta: {field: value}`, one field of the post type class | `meta_query` with `'compare' => 'IN'` and `'type' => 'BINARY'` over the stored forms of `value` (the text; an `Int`'s decimal text; `'1'` for true, `'0'` and `''` for false), and with `'relation' => 'OR'` a `'NOT EXISTS'` clause when `value` is the field's default |

`IN` keeps a value as it is, where WordPress trims a value compared with
`=`, and `BINARY` compares bytes, as Haxe compares strings, where the
table's collation would match `monday` to `Monday`. A term filter by slug
includes the posts of the term's child terms, as WordPress does. Ordering
by a meta field is not supported yet (`wordpresshx-g4.3`): WordPress sorts
a post without a stored value as NULL, first or last, where it reads as the
field's default.

<a id="posts-by-their-ids-and-without-some"></a>**Posts by their IDs, and without some.** More posts by the author of a
recipe, and the related recipes whose IDs an editor wrote as `12,7,31` in the meta field `related`:

```haxe
final more = Posts.list(Recipe, {author: recipe.authorId, exclude: [recipe.id], perPage: 3});
final related = Posts.list(Recipe, {ids: [for (id in recipe.meta.related.split(",")) Std.parseInt(id) ?? 0]});
```

The second line in PHP:

```php
$ids = wp_parse_id_list( get_post_meta( $recipe->ID, 'related', true ) );
// Without this test, an empty list gives the newest recipes: WP_Query takes an empty post__in for no filter.
$related = ! $ids ? array() : get_posts( array(
    'post_type'      => 'recipe',
    'post__in'       => $ids,
    'orderby'        => 'post__in',
    'posts_per_page' => -1,          // otherwise only 5
) );
```

- `ids` gives the posts in the order of the IDs, each once, or in the order of `orderBy`. An `order` without `orderBy` is a compile error
  (`WPHX7930`). Without `perPage` and `page` it gives all of them.
- An empty list of `ids` gives no posts, and an empty `exclude` leaves none out. An ID below 1 is no post, so
  `Std.parseInt(id) ?? 0` drops a text that is no number. The `?? 0` is needed, because `Std.parseInt` gives null for such a text.
- The other rules stay: an ID of another type, of a post in the trash, of another status than `status`, or of a post that
  the user may not read is left out. So the list can be shorter than `ids`.
- WordPress ignores `post__not_in` beside `post__in`. Here `ids` and `exclude` work together.

<a id="every-post-of-a-list-listall"></a>**Every post of a list: `listAll`.** `Posts.list` gives 10 posts, or at most 100 with `perPage`. `Posts.listAll` gives every
post that matches, with one query for the posts:

```haxe
final pages = Posts.listAll(Page, {orderBy: MenuOrder, order: Asc});
```

It has no limit of its own. Only the memory
and the time of the request bound it, because the array holds every post. PHP stops the request with an error when they run out.
It passes `nopaging => true`, so a `pre_get_posts` action that sets a page size does not cut the list. An action can still
change the query in another way, such as `nopaging => false` or a condition of its own, as it can for every `WP_Query`.
So use it for lists that you know to be small, such as the
pages of a site or the children of a page. For a list that grows with the site, show pages with `listWithTotal`.
`perPage` or `page` in it is a compile error (`WPHX7929`).

<a id="several-statuses"></a>**Several statuses.** `status: [Draft, Pending]` gives the posts of both in one list. It can be a variable of the type
`Array<PostStatus>`. An empty list gives no posts. The rule for each status stays: `Posts.list(Task, {status: [Publish, Draft]})`
gives a visitor the published tasks, an author these and their own drafts, and an editor everything, and `total` counts the
same posts. WP_Query cannot do this: its `perm` is one rule for all the statuses, so `readable` lists, and counts, the drafts of others. The
read adds a condition to its own query, with the filter `posts_where`: a status that the user may read from everybody, or the user's own posts of
the other ones. If a `pre_get_posts` action of another plugin sets `suppress_filters`, WordPress does not ask this condition. The list is then empty and its total 0,
for an administrator too, because the query could count posts that the user may not read. A list of one status does not need the condition.

What WordPress may return, and what plugin code gets:

- **Reads run as the current user**, as `WP_Query` does. A published post
  reaches every visitor, unless its type is
  [`hiddenFromVisitors`](#posts-that-visitors-cannot-see); a post with another status is returned only when
  the user may read it (`read_post`), and a list's `perm` makes the
  database count only those. Post type classes have the capabilities of
  posts, so `perm` checks `read_private_posts` and `edit_others_posts`. A
  visitor, and cron or WP-CLI as user 0, get published posts only: a
  visitor's list of another status is empty without a query, since
  WP_Query's `perm` would count the posts that have no author (`post_author`
  0, as an import can leave them) for user 0, and core REST refuses such a
  list to a visitor. Post meta
  `auth` governs writes only: every meta value is in the type's REST API, except
  for a type with `hiddenFromVisitors`, and a `Public` route that returns
  `meta` publishes it. A password-protected
  post returns its title, slug and meta, as core REST does, and WordPress
  leaves it out of a visitor's search.
- **Empty and error stay apart.** `find` gives null for no post, a post of
  another type or with a status outside `PostStatus`, one the user may not
  read, or an id below 1. A list that matches nothing is `[]`, or
  `{posts: [], total: 0, pages: 0}` with its total. `Terms.forPost` gives `[]` for a post without terms,
  and null while the taxonomy is not registered (before `init`), when
  WordPress answers an error (`WP_Error`), or when the post is no longer one
  that `find` returns.
- **Before `init`.** The generated plugin registers its post types and
  taxonomies on `init`. Until then, as in a callback of `plugins_loaded` or
  `after_setup_theme`, `find` gives null, and a list of the post type, or
  with a `term` of the taxonomy, is empty without a query: WordPress would
  give a link as a blog post's and report `_doing_it_wrong()` for the read
  check, and would match no term.
- <a id="the-total-of-a-list"></a>**Only `listWithTotal` counts.** To know how many posts match on
  all the pages, the database goes through every matching row, and WordPress runs
  one more query, or two for a page past the last. So `Posts.list` is the posts
  alone, and `.total` on it does not compile. Its `length` is the number of posts on
  this page, at most `perPage`. `Posts.listAll` needs no count: its `length` is the total. Call `Posts.listWithTotal` where the code shows the total or links to
  the pages.
- **Totals as core REST counts them.** `total` is `found_posts`, and
  `pages` is `total` divided by the page size, rounded up: the
  `posts_per_page` that WordPress used, which a `pre_get_posts` action can
  change, as core REST reads it. WP_Query counts
  nothing for a page past the last one; the read then counts again without
  the page, as `WP_REST_Posts_Controller::get_items` does, so such a page has
  no posts and the real total. A post that the read check leaves out after
  the query still counts.
- **WordPress's filters run.** `pre_get_posts` and the `posts_*` SQL
  filters apply, as for any `WP_Query` and core REST's lists, so a
  multilingual or membership plugin narrows the list and its total alike.
  Only the reads [that ask no permission](#code-without-a-user-an-import)
  suppress the SQL filters. Whatever a
  filter puts in the results, a post of another type or status, or one the
  user may not read, is left out.
- **Meta values are the stored ones.** Each field is read with
  `get_metadata_raw` (the `get_post_metadata` filter runs; the registered
  default does not), and decoded with the rules of the generated sanitize
  callbacks: a `String` field takes a string; an `Int` field an int or its
  canonical decimal text within Haxe's range; a `Bool` field `true`, `'1'`
  or `1`, and `false`, `''`, `'0'` or `0`. No row, or any other value, reads
  as the field's default, so a value stored before the plugin was active in
  another form, such as `'yes'` or `'042'`, reads as the default; it does not
  match a `meta` filter for the default, which compares stored forms. Core
  REST answers such a value differently: `'042'` as 42, and `'yes'`, which
  is no boolean to it, as null.
  With two rows for one key, the read takes the first and the filter
  matches either.
- **The caches.** The reads use WordPress's own query, post and meta caches:
  WP_Query fills the meta and term caches of every post it finds, so the
  meta and the terms of each post cost no query of their own.

How it is built. The three functions are macros. In the compile that
checks the plugin, each checks its post type and taxonomy against
`WordPress.plugin`, after typing when Haxe types the read before the
declaration. The private PHP compile, which does not type the declaration,
takes the names that the generated registration uses from the plan, and
refuses a plan whose meta fields, keys, types or defaults differ from the
class's (`WPHX7005`). Each call expands to a private function of
`wordpresshx.api._internal` with those names, which only the expansion
reaches, so no call skips the checks; the PHP backend's functions are
private to it as well. The reads and writes of one post type share one
generated function that reads its post meta, so a further `Posts.find` adds
about 150 bytes of PHP, and a new field costs its two or three lines once, not
in each call. The PHP backend (`PhpTypedReads`)
builds the array above and narrows every value WordPress returns, as
`Posts` does; on other targets, and in the browser script's compile, a read
throws, as the rest of the API does. The plan is not changed.

These are compile errors at the line that causes them: a post type class
that `postTypes` does not declare (`WPHX7980`), a post type or taxonomy
written as a string or through a conversion (`WPHX7981`, `WPHX7990`), a
`meta` field the class does not have (`WPHX7984`), none or two of them
(`WPHX7985`), `meta` for `Post`, `Page` or a class without fields
(`WPHX7986`), a `term` or `meta` that is not an object literal of its fields
(`WPHX7987`), a taxonomy that `taxonomies` does not declare (`WPHX7988`) or
does not attach to the post type (`WPHX7989`), a post for `Terms.forPost`
that no read returned (`WPHX7991`), a `find` by something other than one id,
slug or meta field (`WPHX7920`), a `listWithoutPermissionCheck` or `listAllWithoutPermissionCheck` without a
`status` (`WPHX7062`), a `perPage` or `page` in `listAll` (`WPHX7929`), an `order` of `ids` without `orderBy` (`WPHX7930`), a `parent` for a post type that is not hierarchical (`WPHX7923`), an unknown option (`WPHX7007`),
the errors of [`with`](#the-author-excerpt-and-image-with), and Haxe's own error for a value of another type.

Checked by `packages/cli/scripts/test-wordpress-api.py`, which compiles a
driver with the stock PHP target and a hand-written plan and runs it against
stand-ins on the host's PHP and PHP 7.4 and 8.4: the WP_Query arguments of
each option, written by hand; the count again past the last page; posts of
other types, statuses, and unreadable drafts; meta values of every PHP type
and form; links, dates and terms of the wrong type; a post type and a
taxonomy that are not registered yet; an empty slug; a visitor's list of pending posts; a
page size that `pre_get_posts` changed; and a read compiled without a plan
and with five plans that differ from the source. `packages/cli/scripts/test-project-api.py` checks
each compile error by line and text, typed before and after the declaration,
and that every form types with its result type.
`scripts/scaffold/test-plugin-queries.py` builds a plugin with `wphx build`,
seeds WordPress 7.0, in a time zone six hours behind UTC, with tasks of
every status (one draft without an author, which WP_Query counts for a
visitor), a password-protected task, core posts and a page, a
hierarchical and a flat taxonomy, and meta stored by WordPress and by other
code (a second row, `''`, `'yes'`, `'042'`), and checks through the plugin's
routes, as a visitor and as users of each role: lists (one with an empty slug) against
hand-written titles, totals and pages and against the same query written by
hand with `new WP_Query`; 14 single reads with their meta (one field whose
default is true), link, date, and terms of both taxonomies, 7 of them also
against core's own REST API for the same post; the terms of core posts; a
page by id; and that a list of six posts runs as many queries as a list of
one. It also checks, against hand-written titles, lists by IDs (in another order, twice, of another type, in the trash, a draft, no ID at all), lists without
some posts, lists of two and three statuses with their totals and pages for users of each role, and `listAll` for twelve
pages, also while another plugin sets a page size. Last, an editor creates the topic "Fish & Chips" through core REST,
and an author and the editor each publish a task with an apostrophe and `&`
in its title. The lane compares, with hand-written values, core REST's
stored and rendered titles, the plugin route's answer, and the markup of a
block whose loader reads the tasks with `Posts.list` and `Terms.forPost` and
whose server HXX prints them as text and in attributes. It also checks that
the text a browser shows from that markup is what the users typed.

Limits: one term filter by slug, one `meta` filter by
equality; no ordering by meta, no date, offset or
other WP_Query argument, and no way to pass one: any raw argument could
change what the typed result reads, so each waits for a typed option or a
reviewed boundary (`wordpresshx-g4.4`); a post type class is not a REST answer
or a loader result yet (`wordpresshx-khj.1.88`), so a route or a loader
copies the fields it needs into a record of its own, as the examples do.

### The author, excerpt and image: `with`

A post has the ID of its author, and no more about the author, its excerpt or its featured image, because each of them costs
queries or work. `with` names the ones that you want. The posts then have a field for each:

```haxe
// RecipeCard.hx
typedef RecipeCard = {
    final title:String;
    final link:ValidatedUrl;
    final date:String;
    final author:String;
    final excerpt:RenderedContent;
    final hasImage:Bool;
    final image:RenderedContent;
}

// Recipes.hx, with `load: Recipes.newest` in the block
public static function newest(block:RecipesBlock):Array<RecipeCard> {
    return [
        for (recipe in Posts.list(Recipe, {perPage: block.count, with: [Author, RenderedExcerpt, FeaturedImage(Medium)]}))
            {
                title: recipe.title,
                link: recipe.link,
                date: recipe.date.formatDate(),
                author: recipe.author?.name ?? "",
                excerpt: recipe.renderedExcerpt ?? Posts.noContent(),
                hasImage: recipe.featuredImage != null,
                image: recipe.featuredImage?.html ?? Posts.noContent()
            }
    ];
}

// markup/RecipeCards.hx
<section><h3><a href={card.link}>{card.title}</a></h3><p>{card.date} {card.author}</p><div>{card.excerpt}</div><if {card.hasImage}><div>{card.image}</div></if></section>
```

| Part | Field | Type of the field |
| --- | --- | --- |
| `Author` | `author` | `Null<PostAuthor>`: `id` and `name`, the name that the user chose to show |
| `RenderedExcerpt` | `renderedExcerpt` | `Null<RenderedContent>`: what a theme prints with `the_excerpt()` |
| `FeaturedImage(size)` | `featuredImage` | `Null<PostImage>`: `html`, `url`, `alt`, `width`, `height` and `id` |

`with` works in `find`, `list`, `listAll`, `listWithTotal` and the reads without a permission check. A read without it runs no
query more, and its plugin gets no code for it. A field that the call did not ask for is a compile error where you use it.

**The type of such a post** is `PostOf<Recipe> & WithAuthor`, or `Post & WithAuthor` for a post of WordPress, with
`WithRenderedExcerpt` and `WithFeaturedImage` for the others. You need it only for a parameter, such as
`function byline(recipe:PostOf<Recipe> & WithAuthor):String`. The
writes of `Posts` take such a post too, and `Updated(post)` gives the plain post, without these fields.

**The author.** `author` is null for a post without one and for a user who was deleted. The login name and the e-mail
address are not in it. But WordPress shows the login name as the name of a user who never chose another one.

**The excerpt** comes in a `<p>`, so put it in a `<div>`: a browser ends a `<p>` where another one starts.

- For a post without an excerpt of its own, WordPress renders the whole content and takes the first 55 words.
  A list of 20 such posts renders 20 contents, with what their blocks cost.
- It is null for a post with a password, until the visitor gives it. An administrator is no exception, and neither
  is a read without a permission check.
- A block in a post can show the excerpts of other posts. The limits are those of
  [`renderedContent`](#the-content-of-a-post-storedcontent-and-renderedcontent): null for the post that is being rendered,
  and below two posts inside each other.

**The image.** `featuredImage` is null for a post without one, and when WordPress has no image for the file. A PDF has one when
WordPress made a preview of it. The size is `Thumbnail`,
`Medium`, `MediumLarge`, `Large`, `Full`, or the name of a size that your plugin or theme registered with
`add_image_size`: `FeaturedImage("recipe-card")`. WordPress takes the full image for a name that it does not know.

- `html` is the `<img>` that a theme prints: with `srcset` and `sizes`, from which a phone loads a small file, and with
  WordPress's `loading` and `decoding`. A page prints it as it is. An admin page and the editor's preview of a block filter
  it with `wp_kses_post`, which removes `srcset`, `sizes` and `decoding`.
- For an `<img>` of your own, give `url` to a `ValidatedUrl` field of the loader's record,
  as you do with `link` ([links](#links-in-a-loaders-result)): `{image: recipe.featuredImage?.url ?? ""}`. The type of `url` is
  `String`, because plugin code without markup has no `ValidatedUrl`.
- `alt` is the alternative text of the media library, `""` without one. `width` and `height` are 0 when WordPress does
  not know them, as for an SVG.

**The number of queries does not grow with the list.** Before it makes the posts, a list reads all their authors with two
queries, and all their images with two. What the blocks and shortcodes in a content ask the database comes on top. So does one query
for each post of a deleted user with `RenderedExcerpt`, as in a theme.

**A page tree** needs `parentId` and `menuOrder`, and all the pages, not only the first 100, which [`Posts.listAll`](#every-post-of-a-list-listall) gives. The parent of a published page can
be a draft or private, and is then not in the list, so this puts the page at the top:

```haxe
typedef PageRow = {
    final title:String;
    final link:String;
    final level:Int;
}

/** Every published page below its parent. A page whose parent is not published is at the top. */
public static function rows():Array<PageRow> {
    final pages = Posts.listAll(Page, {orderBy: MenuOrder, order: Asc});
    final listed = [for (page in pages) page.id => true];
    final children:Map<Int, Array<Post>> = [];
    for (page in pages) {
        final parent = listed.exists(page.parentId) ? page.parentId : 0;
        final siblings = children[parent] ?? [];
        siblings.push(page);
        children[parent] = siblings;
    }
    final rows:Array<PageRow> = [];
    function add(parent:Int, level:Int):Void {
        for (page in children[parent] ?? []) {
            rows.push({title: page.title, link: page.link, level: level});
            add(page.id, level + 1);
        }
    }
    add(0, 0);
    return rows;
}
```

For the pages directly below one page, `Posts.listAll(Page, {parent: page.id, orderBy: MenuOrder, order: Asc})` is enough.

These are compile errors at the text that causes them: a `with` that is not written in the call as a list, since the
compiler must know the fields (`WPHX7926`); a name that is no part, or `FeaturedImage` without a size (`WPHX7927`); a part
twice (`WPHX7928`); and `FeaturedImage` for a post type class without `Thumbnail` in its `supports` (`WPHX7924`).

Checked by `packages/cli/scripts/test-project-api.py` (each compile error, and that its fix compiles), by
`packages/cli/scripts/test-wordpress-api.py` (the values and the order of the WordPress calls, against stand-ins) and in
WordPress 7.0 by `scripts/scaffold/test-plugin-queries.py`: the parts against core's REST answer, the
`<img>` of a block against WordPress's own, the number of queries for two posts and for six, and the page tree.

Limits: no stored excerpt, no avatar or other field of a user, one image size for a read, no gallery and no other image
than the featured one. A route's answer can also hold `renderedExcerpt` and `html`, as text that WordPressHx does not filter;
write `?? Posts.noContent()` after one that can be null.

### The date of a post: `PostDate`

`post.date` of a `Post` and a `PostOf<Task>` is a `PostDate`: a moment, which
knows its clock. It is never null. A draft or a pending post that nobody gave a date has none until it
is published: `date.isSet()` is false. (WordPress's own `post_date` of such a post is
the time of its last save.)

| To | Write |
| --- | --- |
| show it to a visitor | `post.date.formatDate()` and `post.date.formatTime()`: the date and time format of the site's settings, its time zone and its language; `formatDate("j F Y")` for a [format](https://www.php.net/manual/en/datetime.format.php) of your own |
| fill a `datetime-local` field | `when: post.date.siteText()` in the loader's record, such as `2027-01-05T09:00` on the site's clock, and `value={task.when}` in the markup |
| read that field back | `date: PostDate.site(form.when)`, and `date: form.when == null ? null : PostDate.site(form.when)` for a field that a request may leave out |
| compare with now | `post.date < PostDate.at(Date.now())` |
| know whether WordPress schedules a post with this date | `post.date.isFuture()`: it is a minute or more ahead |
| sort | `posts.sort((a, b) -> a.date.compare(b.date))`, the earliest first and posts without a date last |
| give another post the same date | `Posts.create(Post, {title: "Part 2", date: post.date})` |
| answer it from a route | the record's field `final date:PostDate`: `"2027-01-05T14:00:00Z"`, or `""` for none (a text that was no date comes back behind a `?`); JavaScript's `new Date(post.date)` reads it |
| calculate with it | `post.date.moment()`, a `Null<Date>`, and `PostDate.at(date)` for the way back |
| store it in post meta | `post.date.gmtText()`, and `PostDate.gmt(text)` for the way back |

- **The date of a post can be written back as it is.** `date: post.date` in a save of the
  same post leaves its date alone, also for a draft without a date, which stays without one. It
  needs no right to publish. The date must still agree with the status that the post has: when
  the time of a scheduled post has passed and no cron job ran, such a save is `Refused(DatePassed)`,
  and a save without the `date` and the `status` publishes the post, as WordPress does; the answer has its new status. In the same way such a save takes a published post whose date is
  still to come off the site until that date. A `PostDate` without a date, `PostDate.none()`, leaves the
  date of a post as it is, as a null does; there is no way to take a date away.
- **The other way round does not compile.** A `PostDate` is not a `String`, so
  `PostDate.site(post.date)` is an error, and so is `date: "2027-01-05T09:00"` (`WPHX7922`). `wphx`
  adds the form to write. A date inside a text, such as `'On ${post.date}'`, is an error too:
  write `'On ${post.date.formatDate()}'`. In the markup package it is [`WPHX7705`](#wphx7705). A
  helper outside that package which only markup calls is not checked for it.
  (`Std.string(post.date)` and `trace` take any value, and give the text in UTC.)
- **No date is neither before nor after another.** `<`, `>`, `<=` and `>=` are false when
  one of the two is no date, `isFuture()` is false, and the formats are `""`. The operators work in
  plugin code, not in markup.
- **Markup gets a text.** Server HXX runs in another PHP runtime, without the functions
  of `PostDate`: let the loader answer `day: post.date.formatDate()` in its record, a `String`.
- **Summer time.** WordPress keeps the UTC date of a post and shows it on the site's clock.
  A time that the clock skips in spring is read as that much later, mostly one hour. The hour
  that comes twice in autumn is read as the first of the two, so a post in the second
  one moves by an hour when a form writes its `siteText()` back. `date: post.date` keeps it.
- **A form that nobody changed** sends the text of `siteText()`, and `PostDate.site`
  reads the same moment from it. It has seconds when the date has some. The empty
  text of a draft without a date is `Refused(InvalidDate)`: write
  `form.when == "" ? null : PostDate.site(form.when)` where an empty field means no change.
- **After a change of the site's time zone** `formatDate()` shows an older post on the new
  clock. WordPress's `get_the_date()` in a theme shows the local date that was stored with
  the post.

Checked by `packages/cli/scripts/test-wordpress-api.py` (each function, against stand-ins on
PHP 7.4 and 8.4, and the compile errors) and in WordPress 7.0 by
`scripts/scaffold/plugin-content-fields.py`: a published and a scheduled post at both
changes of the clock in New York, on a site at UTC+5:30 and in UTC, and a
draft without a date; the text of a form, `date: post.date`, a copy and the answer of a route, with the dates in the
database the same after each save.

### Code without a user: an import

A cron job, an import or a WP-CLI command without `--user` runs without a
user, so `Posts.find` and `Posts.list` give it only published posts. The
reads that ask no permission say so in their name, as the writes do. This
import makes a draft of each row, and changes that same draft in its next run:

```haxe
for (row in rows) {
    final known = Posts.findWithoutPermissionCheck(Item, {meta: {number: row.number}});
    final stored = if (known == null) {
        Posts.createWithoutPermissionCheck(Item, {title: row.title, content: row.text, meta: {number: row.number}}).match(Created(_));
    } else {
        Posts.updateWithoutPermissionCheck(known, {title: row.title, content: row.text}).match(Updated(_));
    };
    if (!stored) failures++;
}
```

The same in PHP. Without `post_status` the query finds no draft, and a forgotten
`wp_slash` takes the backslashes out of the text. For an empty `$row['number']`
WordPress leaves the condition on the value out, so the import overwrites the
oldest item. WordPress also compares without regard to case, so `a-17` finds
`A-17`. Nothing reports any of these:

```php
foreach ( $rows as $row ) {
	$known  = get_posts(
		array(
			'post_type'   => 'recipe_box_item',
			'post_status' => array( 'publish', 'future', 'draft', 'pending', 'private' ),
			'numberposts' => 1,
			'orderby'     => 'ID',
			'order'       => 'ASC',
			'meta_key'    => '_recipe_box_number',
			'meta_value'  => $row['number'],
		)
	);
	$post   = array(
		'post_type'    => 'recipe_box_item',
		'post_title'   => wp_slash( $row['title'] ),
		'post_content' => wp_slash( $row['text'] ),
	);
	$stored = $known
		? wp_update_post( array( 'ID' => $known[0]->ID ) + $post, true )
		: wp_insert_post( $post + array( 'meta_input' => array( '_recipe_box_number' => wp_slash( $row['number'] ) ) ), true );
	if ( is_wp_error( $stored ) ) {
		++$failures;
	}
}
```

- **A key finds one post.** `find` and `findWithoutPermissionCheck` take an id,
  `{slug: ...}` or `{meta: {field: ...}}` with one field. They look among the
  posts of every status in `PostStatus`, so not in the trash, and give the
  oldest one. The value is compared as WordPress stores it, after
  `sanitize_title` or the field's `sanitize` method, byte for byte. The post that
  comes back always has it, also when another plugin's `pre_get_posts` action
  changed the query.
- **`Terms.forPost` asks the read permission.** It reads the post again as
  `Posts.find` does, so without a user it is null for a post that is not
  published, also for one that `findWithoutPermissionCheck` gave.
- **A null or empty value finds nothing**, and so does the field's default,
  such as `0` for `number = 0`, which every post without a value reads. So a row
  without a number changes no other row's post, but it makes a new one in each
  run: skip such a row. When the default can be a real number of a row, choose
  another one, such as `number = -1`. Skip also what a `sanitize` method turns into a
  text that is not the default, such as `"none"`: all those rows would share one post.
- **Give the key field an `auth`**, as in
  `PostTypes.of(Item, {auth: {number: ManageOptions}})`. Everyone who may edit a
  post may write a field without one. A contributor could then give a draft of
  their own the number of another item, and the import would write that
  item's text into it. The unchecked writes ask for no `auth`.
- **A meta field is a better key than a slug.** WordPress changes a slug that is
  taken (`soup-2`), and drops the slug of a pending post when it is saved without
  a user. Two drafts, and two pages below different parents, can have the same
  slug, and `{slug: "about"}` gives the older one.
- **What it does not do.** Two runs at the same time can both find nothing and
  both create the post. The search looks at the first 100 posts with the value, so
  a value that many posts share is no key. WordPress has no index on meta values, so
  each row of a large import costs a search through that field's values.
- **`Posts.listWithoutPermissionCheck(Item, {status: Draft})`** is `Posts.list`
  for the same kind of code, such as the cron job below. The `status` must be written, and is not a literal null (`WPHX7062`).
  `Posts.listAllWithoutPermissionCheck` gives [every post](#every-post-of-a-list-listall) instead of a page.
  It leaves out a post of a status that you did not name, whatever another plugin did to the query;
  check a `meta` filter again in the loop before you change or delete a post. It has no form with a
  total, and `Posts.listWithTotal` is none: without a user it finds no draft, and its total is 0. When the loop changes
  the status or deletes the posts, read page 1 again, not page 2. A `search`
  leaves out posts with a password, as WordPress does without a user.
- **The import runs from an action** that you declare with `Hook.declareAction` and
  schedule with `wp_schedule_event`, for which there is no typed function yet, or from
  a route or an [admin page](#admin-pages).
- **These reads give a draft, a private post and its meta to anyone.** Never
  answer, print or send what they return to somebody who did not pass a check of
  your own. For a route, a block or a page, `Posts.find` and `Posts.list` are
  right. The SQL filters with which another plugin hides posts from the current
  user or language do not run for the unchecked reads; `pre_get_posts` does.

This cron job publishes the imported drafts a week after their import. `Draft`
alone would give everybody's drafts, also the unfinished text of a contributor who
may not publish. So the import marks its posts with two fields of `Item` that have an
`auth` too: `imported = false`, and `importedAt = ""`, in which it writes
`PostDate.at(Date.now()).gmtText()` when it creates the post, and not when it updates one. A draft has no `date` of its own to ask, unless
it was given one. The job asks for the 100 drafts that were saved longest ago, because WordPress moves the date
of such a draft at each save. So a run after a large import stays short, and leaves the rest to its next run. When the
import also updates its drafts, new ones can be before old ones: use `Posts.listAllWithoutPermissionCheck` then, which gives
every draft. A loop until no draft is left would not end when one of them
stays a draft:

```haxe
final weekAgo = PostDate.at(DateTools.delta(Date.now(), -7 * 24 * 3600 * 1000.0));
for (item in Posts.listWithoutPermissionCheck(Item, {status: Draft, meta: {imported: true}, perPage: 100, order: Asc})) {
    final imported = item.meta.imported && PostDate.gmt(item.meta.importedAt) < weekAgo;   // false for a text that is no date
    if (!imported) continue;
    switch Posts.updateWithoutPermissionCheck(item, {status: Publish}) {
        case Updated(_):
        case Refused(_) | Failed(_): missed++;
    }
}
```

A cron job is not always without a user: with `ALTERNATE_WP_CRON`, WordPress runs
it inside the request of a visitor, as that visitor, who can be an administrator;
`wp --user=admin` is another case. The unchecked reads and writes ask no
permission there either, but WordPress makes that user the author, and filters
HTML by what that user may post: an administrator's scripts are stored as they are.
WP-CLI without a user, as in `wp cron event run --due-now`, turns the filter off for everything.
<a id="writes-without-a-user"></a>So an import of text from another site must not count on that filter: a script in it would run
on the post's own page and in each block that shows the post.

### A link to edit one post

In a loader, pass the post that you read to `Posts.editUrl`. For example, take the first page
of drafts and keep the ones the current user can edit.

```haxe
import wordpress.hx.output.ValidatedUrl;

typedef DraftLink = {
    final title:String;
    final edit:ValidatedUrl;
}
```

```haxe
public static function drafts():Array<DraftLink> {
    final links:Array<DraftLink> = [];
    for (task in Posts.list(Task, {status: Draft})) {
        final edit = Posts.editUrl(task);
        if (edit != "") links.push({title: task.title, edit: edit});
    }
    return links;
}
```

In server HXX, write `<a href={link.edit}>{link.title}</a>`. The post record keeps
the post type with the ID. An ID alone is a compile error, as is a `PostOf<T>`
whose type the plugin never declared. The SDK checks that the post still exists,
has the expected type and is in a supported status. WordPress then checks
`edit_post` and builds the address with `get_edit_post_link`, including the
site's installation path. A missing post or a refused edit gives `""`.

The result is a raw string, like `post.link`. A filter can change it. The
loader adapter checks the `ValidatedUrl` field before markup sees it, and
server HXX applies `esc_url` when writing the link. A refused URL leaves an
empty `href`. The URL rule allows other HTTPS hosts, so the link alone
does not establish the destination's identity.

### The content of a post: `storedContent` and `renderedContent`

No read of a post or a list returns its content, so a list of 100 posts does not
carry it, and an answer cannot publish it by accident. Two functions read it for
one post, a `PostOf<Task>` or a `Post`:

| Call | Gives | To whom |
| --- | --- | --- |
| `Posts.storedContent(post)` | `Null<String>`: the text as it is stored, with its block comments; core REST's `content.raw` | a user who may edit the post (`edit_post`), also when it has a password |
| `Posts.storedContentWithoutPermissionCheck(post)` | the same | anyone: for a cron job |
| `Posts.renderedContent(post)` | `Null<RenderedContent>`: the HTML after the `the_content` filters, with blocks and shortcodes rendered; core REST's `content.rendered` | a user who may read the post, and has given its password if it has one; an administrator is no exception, as on the site |

Each gives null for anyone else, and for a post that is gone, in the trash, of another
type, or whose type is not registered yet.

**Change a part of the stored text**, such as adding a paragraph, with `Posts.update`. Quotes,
backslashes and block comments come back as they were:

```haxe
final text = Posts.storedContent(task);
if (text != null) {
    switch Posts.update(task, {content: text + "<!-- wp:paragraph --><p>Done.</p><!-- /wp:paragraph -->"}) {
        case Updated(_):
        case Refused(_) | Failed(_): missed++;
    }
}
```

Test for null first: in Haxe, `null + "text"` is the text `nulltext`. In code without a
user, use `storedContentWithoutPermissionCheck` with `updateWithoutPermissionCheck`: the
checked read is always null there, and the unchecked write would put `nulltext` in
place of the content. WordPress
then filters the whole text, the part that was there too, as for a user without
`unfiltered_html`.

**Show a post** with its rendered content. A loader reads it, and markup prints it.
Put the record in a file of its own: the markup compile reads the whole file that
holds a type it uses, and refuses code there that only plugin code may use.

```haxe
// Shown.hx
typedef Shown = {final title:String; final content:RenderedContent;};

// Recipes.hx, with `load: Recipes.newest` in the block
public static function newest(block:RecipesBlock):Array<Shown> {
    return [
        for (recipe in Posts.list(Recipe, {perPage: 3}))
            {title: recipe.title, content: Posts.renderedContent(recipe) ?? Posts.noContent()}
    ];
}

// markup/RecipeList.hx
public static function render(block:RecipesBlock, recipes:Array<Shown>):ServerMarkup {
    return <div><for {recipe in recipes}><article><h2>{recipe.title}</h2>{recipe.content}</article></for></div>;
}
```

- **The two kinds of text have different types.** `RenderedContent` is a type of its own.
  Server HXX prints it as HTML, and a `String`, such as the stored text, always
  escaped. Rendered content as the `content` of `Posts.update`, which would replace
  the blocks with their HTML, stored text as `RenderedContent`, and a markup
  function that takes one for the other are compile errors. Haxe turns every value into
  text in `content + "more"` and `'$content'`, so there the compiler does not
  stop you: build new content from the stored text only.
- **A page of the site shows it as the post's own page does**, with embedded videos,
  a form that a plugin prints, inline SVG, and a script that was stored in the post. WordPress
  takes scripts out when it stores a post, unless the user of that request may write them: an
  administrator may, and WP-CLI does not filter at all. So clean a text from another site or
  from a visitor before you store it ([more](#writes-without-a-user)): the block
  does not do it for you when it prints the post.
- **Everything else is filtered** with WordPress's `wp_kses_post`, which removes a
  script, an `<iframe>`, a form and an inline SVG, and keeps their text:

  | What | Why |
  | --- | --- |
  | a text that is not, byte for byte, what `Posts.renderedContent` gave in this request (in a PHP worker that keeps its state between requests: in this process): joined, cast, or taken from an option, a cache or another plugin | the type does not say where a text comes from, so the generated PHP checks it |
  | the content of a post type without pages of its own (`is_post_type_viewable`): one with `hiddenFromVisitors`, or one that another plugin declares | there is no page of the site that shows it already |
  | content on an admin page, and in the answer to a request of the REST API, such as the editor's preview of a block, and `content.rendered` of a page that holds the block | a script there would run beside the tools of an administrator |
  | the answers of `admin-ajax.php` and `admin-post.php`, also to a visitor | WordPress calls them admin pages |

  So the editor shows a block without the video, and the page shows it with the video. So does
  a feed. To show the video in more places, print a link to the post (`post.link`). A post type that
  you declare with `PostTypes.of` has pages, so its content is not filtered here, unless it has
  [`hiddenFromVisitors`](#posts-that-visitors-cannot-see). There is no
  supported way to print HTML of your own without a check.
- **Some of it can still differ from the post's own page**: a plugin that adds something only to the
  main post of a page, such as a list of related posts, adds nothing here. A block
  inside a page goes through the page's own `the_content` filters too, as WordPress's
  Post Content block does.
- **A route answers it as JSON text**, unfiltered, as core REST answers `content.rendered`. A
  request body cannot hold it.
- **It depends on who asks**: on the user, and on the password that the visitor
  gave. Do not keep it, or stored text, in an option or a transient that others
  read.
  A plugin that hides text only in the main loop of a page does not hide it here,
  as in core's REST API.
- **The blocks run each time**, so read it for the posts that you show.
- **Posts that show each other end.** A block in the content of a post can show the
  content of other posts. A block in one of those gets null for every post, and a post
  gets null inside itself. So a cookbook can show its recipes, but not the recipes that a
  recipe shows. Without this limit, one of ten posts that each show all ten would
  take almost a million renderings; now it takes ten.
- **Say what to show without the content**, as for every
  [value that can be null](#values-that-can-be-null). `Posts.renderedContent(recipe)`
  alone in the record is a compile error, and the message shows the
  `?? Posts.noContent()`, which is content that prints nothing. The post then shows with
  its title only. To leave the post out instead, test for null and do not add its record.

Checked in WordPress 7.0 by `scripts/scaffold/plugin-content-reads.py`, a part of
`test-plugin-content.py`: the import above, run twice and again after an editor
published, hid and submitted its posts; each read of a post of each status, for an editor, the
author, another contributor, a subscriber and a visitor; a post with a password,
with and without it; an append whose text keeps its quotes, backslashes, block comments and
escapes, byte for byte; rendered content equal to core's, and a post that shows
itself; a block that shows a post with a video, a form, a drawing, a contributor's script, a
password or a private status, beside the post's own page; and a joined text, a text from an option,
a post type without pages, a settings page, the REST API and the editor's preview, which are filtered.
Each check is taken out of a copy of
the plugin, where the draft, the password-protected text, the script or the
wrong post then comes through. `packages/cli/scripts/test-wordpress-api.py` checks the
arguments and the order of the WordPress calls against stand-ins, and
`packages/cli/scripts/test-project-api.py` the compile errors, and that the fix of each
compiles.

Limits: no stored excerpt; no rendered content without a permission check; no
rendering of text that is not a post's; and the content of a revision or an
autosave cannot be read.

### Writing posts: `Posts`

`Posts.create`, `Posts.update`, `Posts.trash`, `Posts.restore` and
`Posts.deletePermanently` write posts of the plugin's own post types, and
WordPress's posts and pages:

```haxe
final added = Posts.create(Task, {
    title: form.title,
    status: Publish,
    terms: {taxonomy: Topic, slugs: ["kitchen"]},
    meta: {due: form.due}
});
return switch added {
    case Created(task): {type: Success, message: '${task.title} is task ${task.id}.'};
    case Refused(_): {type: Error, message: "You may not add a task."};              // nothing was written
    case Failed(null, _): {type: Error, message: "WordPress did not add the task."}; // there is no task
    case Failed(task, _): {type: Error, message: '${task.title} was added in part.'}; // there is one
};
```

```haxe
return switch Posts.update(task, {status: Draft, meta: {done: true}}) {
    case Updated(saved): 'Saved ${saved.title}.';
    case Refused(_) | Failed(_): "Not saved.";
};
```

```haxe
return switch Posts.trash(task) {   // or Posts.deletePermanently(task), from which there is no way back
    case Removed: "Gone.";
    case Refused(_) | Failed: "Still there.";
};
```

The first example in PHP. If a check, a slash or a misspelt key is wrong, PHP
and WordPress report nothing; without `assign_terms` WordPress leaves the terms
out and still answers with the new post's ID:

```php
$type  = get_post_type_object( 'task_board_task' );
$topic = get_term_by( 'slug', 'kitchen', 'task_board_topic' );
if ( ! $topic
	|| ! current_user_can( $type->cap->create_posts )
	|| ! current_user_can( $type->cap->publish_posts )
	|| ! current_user_can( $type->cap->edit_published_posts )
	|| ! current_user_can( get_taxonomy( 'task_board_topic' )->cap->assign_terms )
	|| ! current_user_can( 'assign_term', $topic->term_id ) ) {
	return 'You may not add a task.';
}
$id = wp_insert_post(
	array(
		'post_type'   => 'task_board_task',
		'post_title'  => wp_slash( $title ),
		'post_status' => 'publish',
		'tax_input'   => array( 'task_board_topic' => array( $topic->term_id ) ),
		'meta_input'  => array( '_task_board_due' => wp_slash( $due ) ),
	),
	true
);
if ( is_wp_error( $id ) ) {
	return 'WordPress did not add the task.';
}
```

**The fields** are `title`, `content`, `excerpt`, `slug`, `status`, `date`, `author`,
`parent`, `featuredImage`, `terms` and, for a post type class with fields, `meta`:

```haxe
return switch Posts.create(Post, {
    title: event.name,
    excerpt: event.summary,
    status: Future,
    date: PostDate.site("2027-01-05T09:00"),   // nine o'clock where the site is
    author: event.host,                        // a user's ID
    featuredImage: event.poster,               // the ID of an image in the media library
    terms: [{taxonomy: Category, slugs: ["events"]}, {taxonomy: Tag, slugs: ["summer"]}]
}) {
    case Created(post): 'Scheduled for ${post.date.formatDate()}, ${post.date.formatTime()}.';
    case Refused(DatePassed): "Choose a date that is still to come.";
    case Refused(InvalidDate): "Choose a date and a time.";
    case Refused(_) | Failed(_): "Not scheduled.";
};
```

- **Only the fields given are written**, and a null value, such as an optional
  field that a request left out, leaves its field as it is. WordPress makes one
  exception: when the post is `Pending` after a save and the user may not
  publish, or there is no user, it drops the post's slug, also one that an
  editor gave it. The answer is `Updated` when the call gave no slug. When code
  without a user gave one, it is `Failed`, and a new post is there without it. A new post without a `status` is a `Draft`.
- WordPress stores no post without a title, content and excerpt when its type has
  all three, as `Post` does: that is `Refused(EmptyPost)`. A `Page` or a task
  without any text is stored.
- **Text is stored as given**, with its quotes and backslashes. WordPress
  filters `title`, `content` and `excerpt` as in every save: a user without
  `unfiltered_html`, and code without a user (but not in WP-CLI), cannot store a script, an
  `<iframe>` or an event attribute. Such a save also filters the content that the
  post had before, when it changes only the title.
- **`slug`** can come back different: WordPress cleans it, and makes it unique when
  the post is published or private; for a draft or a pending post it does that
  later, when the post is published. An empty one lets WordPress make it from the title.
- **`status`** is a `PostStatus`. `Future` needs a `date` in the same call. To publish
  a scheduled post now, or a draft whose own date is still to come, give
  `date: PostDate.at(Date.now())` too: with `Publish` alone the answer is
  `Refused(DateAhead)`, since WordPress would keep the date and schedule the post.
- **`date`** is a `PostDate`, which says whose clock it is on: `PostDate.site(text)`
  is the site's time zone, `PostDate.gmt(text)` is UTC,
  `PostDate.at(date)` is a moment of Haxe's `Date`, and `other.date` is the date of
  another post ([more](#the-date-of-a-post-postdate)). A text is `YYYY-MM-DDTHH:MM`,
  as a browser's `datetime-local` field sends it; any other text is
  `Refused(InvalidDate)`, also a date without a time, one with an offset (`+02:00`) and
  an empty text. A text that can be null is a compile error, so say what null
  means: `form.when == null ? null : PostDate.site(form.when)`, where a null date leaves the date
  of the post as it is. A browser sends an empty text for a field that the user left empty
  or cleared, and only your code knows which it means: write
  `form.when == "" ? null : PostDate.site(form.when)` where empty is "no change". WordPress sets
  PHP's time zone to UTC, so `Date.fromString` reads UTC too. A bare `String` is a
  compile error. **The date and the
  status must agree**, since WordPress publishes a `Future` post whose date has
  come and schedules a `Publish` one whose date has not, each without a word: here they are
  `Refused(DatePassed)` and `Refused(DateAhead)`. `status: Future` for a post that is
  scheduled already needs no `date`, but when its time has passed, because no cron job ran, a
  save would publish it: that is `Refused(DatePassed)` too. When the date can be either, ask it:
  `status: date.isFuture() ? Future : Publish`. A date that can be null needs a
  decision first, since a post without one must not go public by accident:
  `status: date.isSet() ? (date.isFuture() ? Future : Publish) : Draft`, also for the `date`
  of a post that you copy, which can be a draft without one. "Ahead" is a minute or more, as in
  WordPress. A draft keeps the date that it is given; one without a date gets it
  when it is published.
- **`author`** is a user's ID, and `0` or an unknown one is `Refused(WrongAuthor)`.
- **`parent`** is the ID of a post of the same type, or 0 for none. Only a `Page`
  has one, and a post type with `hierarchical: true`. The post itself, or one below
  it, is `Refused(WrongParent)`; WordPress would store no parent.
- **`featuredImage`** is the ID of an image in the media library, or 0 for none, on a
  post type that `supports` `Thumbnail`. A PDF or another file without a picture is
  `Refused(WrongImage)`; WordPress would take the old image away.
- **`terms`** sets the terms of one taxonomy, or of several with
  `[{taxonomy: Topic, slugs: [...]}, {taxonomy: Label, slugs: [...]}]`. The post
  has exactly those afterwards, and none with `slugs: []`. The taxonomy must be
  one that the plugin attaches to the post type. A slug without a term is
  `Refused`: no term is created. For an optional one, write
  `slugs: form.topic == null ? null : [form.topic]`. `Category` and `Tag` are WordPress's own, for a
  `Post`. As in WordPress, a post that is saved without a category gets the default
  one: also one that you gave `slugs: []`, at its next save.
- **`meta`** has the fields of the post type class. Each value goes through the
  field's `sanitize` method once (twice when another request adds the first value of
  the same field at that moment). A `Bool` is stored as `1` or `0`.

**The answers.** Read the post of `Created` and `Updated`, not the values that you
sent: it is read again after the write, with the title, the slug and the meta that
WordPress stored, also when WordPress's filter or another plugin changed the
title. It has no content or excerpt, which another plugin's filter can change
or drop unseen; `Posts.storedContent(saved)` shows what is left of the content.
The post that you passed in keeps its old values.

- **`Refused(reason)`** says that nothing was changed, and why
  ([the reasons](#why-a-write-was-refused)). All checks come before the first
  write, so one refused field stops the others too.
- **`Failed(failure)`** says that the write is not complete: WordPress or the database refused
  it, or another plugin stopped it or gave the post another status. WordPress has no transaction: it writes
  the post, then its featured image, its terms and its meta, in the order given, up to the first that fails. So
  `Posts.create` answers `Failed(post, failure)`: `post` is what is there in part, or
  null when there is none. `failure.code` says [what stopped it](#what-stopped-a-write).
  `Posts.trash` and `Posts.deletePermanently` answer a bare `Failed`, because
  WordPress gives no error for them.
- **A result that nothing uses is a compile error**, so a refusal cannot go
  unseen. It finds a call written as a statement. It does not find a result
  that a variable, a comparison or a list holds and nothing reads.

<a id="why-a-write-was-refused"></a>
**Why a write was refused.** Write `Refused(_)` when one message is enough. The
reason tells apart what your code or its input has wrong from a missing right:

```haxe
return switch Posts.update(task, {terms: {taxonomy: Topic, slugs: [form.topic]}}) {
    case Updated(_): {type: Success, message: "Saved."};
        case Refused(NoSuchTerm(slug, _)): {type: Error, message: 'There is no topic "$slug".'};
    case Refused(_): {type: Error, message: "You may not change this task."};
    case Failed(failure): {type: Error, message: 'WordPress did not store all of it (${failure.code}).'};
};
```

| Reason (`PostRefusal`) | When |
| --- | --- |
| `NotAllowed` | the user may not make this write, **or there is no such post**. The two are not told apart, so that a visitor cannot find out which posts exist |
| `NoSuchPost` | only from a function that ends in `WithoutPermissionCheck`: the post is gone, in the trash or of another type |
| `WrongStatus` | the status is a text that no `PostStatus` names, as decoded JSON can hold |
| `InvalidDate` | the text of the `date` is no date and time, such as a typing mistake or an empty field |
| `MissingDate` | the status becomes `Future` and the write has no `date` |
| `DatePassed` | the status is `Future` and the date is not a minute or more ahead |
| `DateAhead` | the status is `Publish` and the date is still to come, also the date that the post has already |
| `WrongAuthor` | there is no such user or, where the user's rights are asked, one who may not edit posts of this type |
| `WrongParent` | not a post of the same type that the user may read, or one below the post itself |
| `WrongImage` | not an image that the user may read, or the post type has no featured image |
| `NoSuchTerm(slug, taxonomy)` | the taxonomy has no term with this slug, such as a misspelt one. `slug` is the one given as WordPress looked it up (`sanitize_title`), so it holds no HTML. `taxonomy` is the registered name, such as `task_board_topic` |
| `EmptyPost` | the post would have no title, content and excerpt, and its type has all three |
| `NotInTrash` | `Posts.restore` of a post that is not in the trash |
| `NoTrash` | `Posts.trash` on a site without a trash |
| `NotRegistered` | the post type or the taxonomy is not registered yet, because the code runs before `init`, or not for this post type |

The user's rights are asked first, so the other reasons reach only a user who may
make the write. A `switch` can name every reason, without `_`; it is then a
compile error when a later version adds one. Nothing is written to the debug log:
the values can come from a visitor, who could fill it.

<a id="what-stopped-a-write"></a>
**What stopped a write.** `Failed(_)` is enough for one message. `failure.code` is the
code of WordPress's own error, such as `db_update_error` when the database refused
the post, or the one that another plugin's error has. Where WordPress reports nothing:

| `failure.code` | When |
| --- | --- |
| `wordpresshx_image` | the post does not have the featured image |
| `wordpresshx_terms` | the post does not have all the terms |
| `wordpresshx_meta` | a meta field does not hold the value, or another plugin refused it for this very post |
| `wordpresshx_changed` | the status, the slug or another field of the post is not the one given, because of a filter; from `Posts.restore`, a filter kept the post in the trash |
| `wordpresshx_gone` | other code trashed or deleted the post meanwhile, or gave it a status or type that `Posts` does not know |
| `wordpresshx_unknown` | an error without a code |

The code is safe to print: whatever another plugin wrote into its error, only lowercase
letters, digits, `_` and `-` are left (`sanitize_key`, whose filter a broken plugin can misuse for all of WordPress). It is for a log or for somebody
who looks after the site, not advice for a visitor, and it can name another plugin. The
error's message is left out, because it can hold HTML or a query of the database.

**What the current user needs.** The capabilities are the ones that the post type
and the taxonomy name, as in WordPress's REST API:

| To | WordPress must allow |
| --- | --- |
| create a post | `create_posts` of the post type |
| write meta to a new post, or together with the status `Publish` | also what editing the post will need: `edit_published_posts` of the post type for a published one, `edit_posts` for another. Changing another author's post to `Private` together with `meta` does not ask for `edit_private_posts` |
| change, trash or delete one | `edit_post`, or `delete_post`, for that post |
| give it the status `Publish`, `Private` or `Future` | `publish_posts`; also for a `slug` on a `Pending` post, which WordPress otherwise drops without a word |
| set a `date` | `publish_posts`, also for a draft. WordPress's editors show the date only to these users; its REST API takes it from a contributor too |
| set another `author` than oneself | `edit_others_posts` of the post type; and the author must have its `edit_posts` |
| set a `parent` or a `featuredImage` | `read_post` for the parent or the image. WordPress's REST API asks nothing here, so it tells a contributor which IDs exist |
| restore one from the trash | `delete_post`, as WordPress's list of posts asks |
| set terms | `assign_terms` of the taxonomy, and `assign_term` for each term; for `Category` and `Tag` that is `edit_posts` |
| write a meta field | the field's own [`auth`](#post-types-and-post-meta) capability (`edit_post_meta`), for each field given, also when its value stays the same |

The answer is also `Refused(NotAllowed)` when the post is null, gone, of another type or
in the trash by now, for an auto-draft and any other status outside
`PostStatus`. It is `Refused(NotRegistered)` before `init` registers the post type.

**Trash or delete.** `Posts.trash` moves the post to the trash, from where the user
can restore it. Moving it is a save too, so for a user without `unfiltered_html`, or
without a user, WordPress filters its content then. On a site whose `EMPTY_TRASH_DAYS` is 0, WordPress would delete it for
good, so the answer is `Refused(NoTrash)`. `Posts.deletePermanently` skips the trash and
deletes the post with its meta, comments and revisions. A post that is in the
trash already is refused by both.

`Posts.restore(Task, id)` brings a post back, with its terms, meta and comments. It
takes an ID, because no read gives a post that is in the trash, and answers as
`Posts.update` does. The post is a `Draft` then, whatever it was before, as in
WordPress's own list, unless another plugin's filter (`wp_untrash_post_status`)
decides otherwise. Restoring is a save too, with the same filter of the content.

**Code without a user.** In a cron job, a WP-CLI command without `--user`, or
an activation that WP-CLI runs, there is no user, so the answer is `Refused(NotAllowed)`.
Code that decides by itself says so in its name:

```haxe
// A cron job that closes the tasks that are past their date
switch Posts.updateWithoutPermissionCheck(task, {meta: {done: true}}) {
    case Updated(_):
    case Refused(_) | Failed(_): missed++;
}
```

`createWithoutPermissionCheck`, `trashWithoutPermissionCheck`,
`restoreWithoutPermissionCheck` and `deletePermanentlyWithoutPermissionCheck` are the others. They ask no permission
at all; they still check the post's type and status and every value. A post created without a user
has no author, unless the call gives one.

**What a visitor may give them is text.** A message that a visitor sends can become the
`title`, the `content`, the `excerpt` or a `meta` field of a new post: in the request of a visitor who
is not logged in, WordPress filters the first three, so no script is stored, and a meta field goes through
its own `sanitize` method, or is plain text that server HXX escapes. The filter keeps
shortcodes and blocks, which run when the content is shown, so let somebody read a
visitor's `content` before you publish it, or keep the message in a `meta` field. A visitor must never
choose the status, the author, the date, the terms, the slug, the parent, the featured image, or which
post is changed, nor a meta field that your code trusts, such as `imported`:
your code decides those. The filter follows the user of the request, not the author of the text: when an
administrator's click stores a visitor's message, WordPress keeps its scripts, so store
the message in the visitor's own request, and only change its status later. Declare the
post type with [`hiddenFromVisitors`](#posts-that-visitors-cannot-see), so that no message has a page.

`Posts.find` and `Posts.list` give code without a user only published posts. To find
the drafts that an earlier run created, use
[`Posts.findWithoutPermissionCheck`](#code-without-a-user-an-import).

**A write in a save callback.** A change of any field but
`featuredImage`, `terms` and `meta` is a save, so WordPress calls the callbacks of `PostTypes.saved` and
`PostTypes.afterSave` for it, once, with the terms and the meta already written
in `afterSave`. **A callback does not run for a save that it makes itself**, of
the same post or another one, so it cannot loop:

```haxe
// on PostTypes.afterSave(Task): runs once, for the user's save
public static function number(postId:Int, update:Bool):Void {
    final task = Posts.find(Task, postId);
    if (task == null) return;
    switch Posts.update(task, {slug: 'task-$postId'}) {
        case Updated(_):
        case Refused(_) | Failed(_): // the user may not edit it
    }
}
```

Other callbacks do run for that save. This one also misses a save that other code
makes in answer to it, such as another plugin's `save_post` callback that
creates a second task. The build does this for `PostTypes.saved` and `PostTypes.afterSave`, and
for `save_post`, `save_post_<type>`, `wp_insert_post` and `wp_after_insert_post` in
`CoreHooks`. A callback of any other action that a write fires, such as
`transition_post_status` or `updated_post_meta`, runs again for its own write,
as in PHP, so it must stop by itself. A change of only `terms`, `meta` or `featuredImage` is no save
and calls none of them. When cron publishes a scheduled post, `afterSave` runs without
a user, so `Posts.update` answers `Refused` there. `saved` runs before a REST
request's terms and meta are written, so the request can replace what the
callback wrote; use `afterSave`.

**Revisions.** A save makes a revision as any save in WordPress does, when the post
type has them. A change of only `terms`, `meta` or `featuredImage` makes none.

These are compile errors at the text that causes them: something other than a
`PostOf<T>` or a `Post`, such as an ID (`WPHX7993`); a field that a post or the
class does not have (`WPHX7994`); a meta field outside `meta` (`WPHX7999`);
values that are not written in place as `{field: value}`, or none (`WPHX7995`);
`meta` of a class without fields (`WPHX7996`); the status `Future` without a `date`
(`WPHX7998`); a taxonomy that is not attached to the post type (`WPHX7989`) or
not a class (`WPHX7990`), or given twice (`WPHX7006`); `Category` or `Tag` on another
post type than `Post` (`WPHX7921`); a `date` that does not say whose clock it is on
(`WPHX7922`); a `parent` or a `featuredImage` on a post type that has none (`WPHX7923`,
`WPHX7924`); a class that the plugin does not declare
(`WPHX7980`); a result that nothing uses (`WPHX7997`); and Haxe's own errors for
a value of another type, a field given twice, an unknown status and a `switch`
without one of the cases.

Checked by `packages/cli/scripts/test-project-api.py` (each compile error, that
its fix compiles, and that a callback does not run for its own saves), by
`packages/cli/scripts/test-wordpress-api.py` (the order of the WordPress calls,
with a post type and a taxonomy that name their own capabilities, against
stand-ins on PHP 7.4 and 8.4), and in WordPress 7.0 by
`scripts/scaffold/test-plugin-content.py`: each write read back through core's
REST API, with quotes, backslashes, serialized text, an emoji and markup, from
users with and without `unfiltered_html`; a write that another plugin stops
halfway; 15 writes that are refused, each with its reason, after which no post, term or meta has changed,
and each of which, on a copy of the plugin without that check, no longer stops
the write (one stops at the next check, with another reason): it goes through, or it stops halfway and answers `Failed`; and an `afterSave` callback that creates one task and changes another,
which runs once, and again and again on a copy without its guard. A third plugin
(`scripts/scaffold/plugin-content-fields.py`) writes each of the fields `excerpt`,
`date`, `author`, `parent`, `featuredImage` and WordPress's categories and tags on a
site that is six hours behind UTC, and restores posts; it checks each refusal of these
in the same way, on a copy without its check.

Limits: `NotAllowed` does not say which right is missing; no password, sticky post,
comment status, menu order or page template; no read of the excerpt as the author
wrote it (`with: [RenderedExcerpt]` reads the one that WordPress shows) nor of the
trash; no writing of terms themselves, so a tag
that does not exist is refused and not created, of users or of
options; `terms` only by slug; no write that puts a meta
field back to having no stored value; the last write wins when two requests
change one post; a meta key with several stored rows gets the value in all of
them, as with `update_post_meta`; and an `Int` that arithmetic took outside 32
bits is stored as the field's default, which `_doing_it_wrong()` reports.

A function with a declared result type may end in a `switch` that covers every
case and returns from each, also inside its last `if` or `try`. The value of
its last `return` may end in such a `switch` too, as in
`return due == null ? "none" : switch state { ... }`: inside `if`, `? :`, `try`,
a block, a case of another `switch`, or after `??`, `&&` or `||`. Without a
declared result type, `wphx build` refuses that ending with `WPHX3400`, because
the PHP that Haxe writes has no `return` at the end: declare the result type.
Known endings that it refuses also with a declared type:

- a `return` whose `switch` is not written in it, but comes from a macro or from
  an `inline` function without a declared result type: give the value to a
  `final` variable with a type, and return that;
- a case that returns only from a `while (true)`: leave the loop with `break`,
  and return after the `switch`;
- an enum abstract matched by its raw values, `case 1:`: name its constants.

## Classic themes: `WordPress.theme`

A project declares a classic WordPress theme instead of a plugin with
`WordPress.theme` in its entry point. A project builds one plugin or one
theme: declaring both is `WPHX8001`. `wphx new theme <name>` writes a theme
project: `Site.hx` with a stylesheet, one menu location (`primary`), a header,
a footer and templates for `Index`, `Single` and `Page`, whose markup
functions are in the markup package, each next to the record of the values
it reads, and a test. The page
[Write a classic theme](../../docs/themes.md) runs it.

```haxe
final class Site {
    public static final definition = WordPress.theme({
        description: "A quiet reading theme, written in Haxe.",
        version: "1.0.0",
        stylesheet: "assets/theme.css",
        header: SiteHeader.render,
        footer: SiteFooter.render,
        templates: [
            Templates.of(Index, Listing.render),
            Templates.of(Single, Article.render),
            Templates.of(Page, PageView.render),
            Templates.of(Archive, ArchiveView.render),
            Templates.of(FrontPage, FrontView.render),
            Templates.of(Search, SearchView.render),
            Templates.of(NotFound, MissingView.render)
        ]
    });
}
```

```haxe
typedef Entry = {
    final title:String;
    final link:ValidatedUrl;
    final date:String;
    final content:PostContent;
    final postClass:String;
    final pageLinks:TemplateTagHtml;
    final comments:TemplateTagHtml;
}

final class Article { // in the markup package
    public static function render(post:Entry):ServerMarkup {
        return <article class={"entry " + post.postClass}>
            <h1 class="entry__title">{post.title}</h1>
            <p class="entry__date"><a href={post.link}>{post.date}</a></p>
            <div class="entry__content">{post.content}</div>
            {post.pageLinks}
            {post.comments}
        </article>;
    }
}
```

The theme's slug, folder name and text domain are the project ID. `name`,
`description`, `version`, `author`, `license`, `namespace` and `updateUri`
are optional, as for a plugin. WordPress has read `Update URI` for themes
since 6.1, and the default is `Update URI: false`. `style.css` also gets
`License URI` for a license wphx knows (`GPL-2.0-or-later`, the default, and
the other GPL versions and `MIT`) and `Tested up to: 7.0`.

### A plugin and a theme of one slug

A site can run a plugin and a theme with the same slug, such as a theme and
its companion plugin. On the site, what wphx names after the slug is then
different in the two, with one exception, the text domain. (Both projects
write a `dist/<slug>.zip`, so keep the two ZIPs in different folders.)

- **PHP classes and functions.** The default namespaces differ
  (`Quiet\Press` and `Quiet\Press_Theme`), so each side runs its own copy of a
  Haxe class that both have. **If you set `namespace` yourself, give the two
  different ones.** wphx builds one project at a time and cannot see that
  another one has the same namespace. PHP has one class of a name, so the
  theme would then run the plugin's version of each class that both have: a
  page can stop with "Call to undefined method", or show the result of the
  other version's code.
- **Translations are shared.** The text domain of both is the slug, and
  WordPress loads one translation file for a text domain. When
  `wp-content/languages/plugins/` has a file for it, WordPress does not read
  the theme's in `wp-content/languages/themes/`, also while the plugin is not
  active, and the theme shows its English texts. A file that you put in the
  plugin's own `languages/` folder is not read while the theme is active. If
  either will be translated, give them different slugs (`wordpresshx-opqj`).

`scripts/scaffold/test-theme.py` runs such a pair in WordPress 7.0, with a
class of one name and other functions on each side.

### Theme supports, menus and the logo

`supports` lists the features of WordPress the theme turns on with
`add_theme_support`, as `ThemeSupport` constructors written in place:

| Constructor | Support | What it gives |
| --- | --- | --- |
| `CustomLogo` | `custom-logo` | a logo set in Appearance > Customize, which a site record reads as `customLogo` (`get_custom_logo()`) |
| `PostThumbnails` | `post-thumbnails` | a featured image for posts, which a post record reads as `thumbnail` (`get_the_post_thumbnail()`) |
| `OpinionatedBlockStyles` | `wp-block-styles` | the block library's opinionated styles (`wp-block-library-theme`), on the front end and in the editor, besides `wp-block-library`, which always loads |
| `ResponsiveEmbeds` | `responsive-embeds` | embeds that keep their aspect ratio as the page narrows |

`title-tag`, `automatic-feed-links` and `html5` (core's comment form and list,
search form, gallery, caption and navigation widgets; WordPress 7.0 no longer
uses the `script` and `style` arguments) are
always on. A field that reads a value of a support the theme does not list is
a compile error at the field (`WPHX8019`), as is a support that is not a
constructor (`WPHX8023`) or is listed twice (`WPHX8027`).

`menus` lists the menu locations that Appearance > Menus offers, each one
`MenuLocations.of(location, description, fallback)` call:

```haxe
WordPress.theme({
    supports: [CustomLogo, PostThumbnails],
    menus: [MenuLocations.of("primary", "Primary menu"), MenuLocations.of("footer-menu", "Footer menu", {fallback: PageList})],
    header: SiteHeader.render,
    footer: SiteFooter.render,
    templates: [Templates.of(Index, Listing.render)]
});

typedef Brand = {final name:String; final homeUrl:ValidatedUrl; final customLogo:TemplateTagHtml; final primary:TemplateTagHtml;}

public static function render(site:Brand):ServerMarkup {
    return <header class="site-header">{site.customLogo}<a href={site.homeUrl} rel="home">{site.name}</a>{site.primary}</header>;
}
```

A record of the header, the footer or `NotFound` reads a location as a field
of type `TemplateTagHtml` named after it: `primary` as `primary`, and a name of
lowercase words joined by hyphens, as many PHP themes use, in camel case
(`footer-menu` as `footerMenu`, `menu-1` as `menu1`). A theme that replaces a
PHP theme of the same slug keeps its location names, so WordPress keeps the
menus assigned to them. The reader writes a location with `wp_nav_menu()` in a
`<nav>` labelled with its description, and `'echo' => false`. While no menu is
assigned, a location writes nothing, which is wphx's default (`wp_nav_menu()`'s
own default is the page list), or with `{fallback: PageList}` the site's pages
(`wp_page_menu()`) in a `<nav>` with the same label. `functions.php` registers
the locations with `register_nav_menus`, the descriptions translated with the
theme's text domain (the label of each `<nav>` is checked in Slovenian, see
[Translations in a theme](#translations-in-a-theme); the registered
descriptions only as messages that `make-pot` finds). A location that no record reads is a compile error at its
`MenuLocations.of` call (`WPHX8018`): no record has a field for it, so no
template could show its menu. (The check is that a record declares the field;
whether the markup prints it is the author's.)
So are a name that cannot be read as a record field, or whose field a value of
the site, a post or the request already has (`WPHX8020`), a location declared
twice or two locations read as one field (`WPHX8021`), `MenuLocations.of`
outside `menus` (`WPHX8022`), a fallback that is not a `MenuFallback`
constructor (`WPHX8024`), a description that is not one line of text
(`WPHX8025`), and a field that names no declared location (`WPHX8026`, or
`WPHX8007` with the location it is close to).

### Templates and their records

`Templates.of(slot, render)` fills one place of WordPress's template
hierarchy. The slot is a `TemplateSlot` constructor, not a file name, so a
misspelt template file, which WordPress would silently ignore, cannot be
written. WordPress picks the template for each request; a request whose slot
the theme does not fill falls back along WordPress's hierarchy, ending at
`index.php`:

| Slot | File | What WordPress uses it for | The render function takes |
| --- | --- | --- | --- |
| `Index` | `index.php` | every request no other template fits, such as the page of posts when the front page is a static page; every theme needs it (`WPHX8003`) | `posts:Array<Entry>`, and optionally a record of the request |
| `Single` | `single.php` | a single post of any post type but pages that has no `single-<type>.php` of its own, a plugin's post types included; an attachment tries `attachment.php` first | `post:Entry`, called once for each post of the Loop, or `posts:Array<Entry>` |
| `Page` | `page.php` | a page without a page template of its own | `post:Entry` or `posts:Array<Entry>` |
| `Archive` | `archive.php` | a category, tag, custom taxonomy, author, date or post type archive without a template of its own | `posts:Array<Entry>`, and optionally a record of the request |
| `FrontPage` | `front-page.php` | the front page, whether it lists the latest posts or shows a static page (Settings > Reading, `show_on_front`) | `posts:Array<Entry>`, and optionally a record of the request; with a static front page the list holds that page, so `post:Entry` is refused (`WPHX8006`). Leave out `FrontPage` unless the front page has its own design: without it, WordPress uses `Page` for a static front page and `Index` for the latest posts |
| `Search` | `search.php` | search results | `posts:Array<Entry>`, and optionally a record of the request |
| `NotFound` | `404.php` | a request that found nothing, answered with status 404 | `site:SiteInfo`, a record of the site's values |

The render function is a public static function of the markup package that
returns `ServerMarkup`. Its first parameter is a record (a `typedef` of
`final` fields), or a list of records, whose field names say what the
template reads:

| Field | Type | Where | Read with |
| --- | --- | --- | --- |
| `id` | `Int` | every post record | `get_the_ID()` |
| `title` | `String` | every post record | `get_the_title()`, written with `esc_html` |
| `link` | `ValidatedUrl` | every post record | `get_permalink()`, checked as described below |
| `date` | `String` | every post record | `get_the_date()` |
| `postClass` | `String` | every post record | `implode( ' ', get_post_class() )`, the classes `post_class()` writes, for `class={"entry " + post.postClass}` |
| `thumbnail` | `TemplateTagHtml` | every post record, with `PostThumbnails` | `get_the_post_thumbnail()`, the featured image, empty without one |
| `content` | `PostContent` | every post record | `the_content()`, buffered and written as it is |
| `pageLinks` | `TemplateTagHtml` | `Single`, `Page` | `wp_link_pages()` for a post split with `<!--nextpage-->`, empty otherwise, written as it is |
| `comments` | `TemplateTagHtml` | `Single`, `Page` | `comments_template()`, buffered: the generated `comments.php`, written as it is |

A list template (`Index`, `Archive`, `FrontPage`, `Search`) may take a second
parameter, a record of the request's values, read after the Loop:

| Field | Type | Where | Read with |
| --- | --- | --- | --- |
| `pagination` | `TemplateTagHtml` | every list template | `get_the_posts_pagination()`, empty when the posts fit on one page |
| `archiveTitle` | `TemplateTagHtml` | `Archive` | `get_the_archive_title()`, such as `Category: <span>News</span>` |
| `searchQuery` | `String` | `Search` | `get_search_query( false )`, the terms as the visitor wrote them, written with `esc_html` |

```haxe
typedef Paged = {final pagination:TemplateTagHtml;}

final class Listing { // in the markup package
    public static function render(posts:Array<Summary>, request:Paged):ServerMarkup {
        return <section class="posts">
            <for {post in posts}><h2><a href={post.link}>{post.title}</a></h2></for>
            {request.pagination}
        </section>;
    }
}
```

`TemplateTagHtml` is HTML that a WordPress template tag rendered with its own
escaping, as `PostContent` is the HTML of `the_content()`: server HXX writes it
as it is in element text, refuses it in an attribute, and no string becomes
one; only the generated reader makes it, and a plugin loader may not return it
(`WPHX7501`). `NotFound`, the header and the footer take one record of the
site's values: `name` (`get_bloginfo( 'name' )`), `description` (the tagline),
`homeUrl` (`home_url( '/' )`, checked like `link`), `customLogo` (with
`CustomLogo`) and the theme's menu locations (see above). reflaxe.php compiles a
markup function that takes at least one value, so a template, header or footer
function that takes nothing is refused (`WPHX8006`).

The generated `includes/TemplateLocals.php` reads exactly the fields the
record declares, inside WordPress's own Loop. A template whose record has no
`content` never runs the `the_content` filters, which have side effects
(other plugins' filters and core's counters for lazy-loaded images).

- **Titles are text.** A title is escaped with `esc_html`. A title that holds
  `<em>` shows the tag as text, where a theme that prints `the_title()`
  shows it as HTML. `esc_html` does not encode a reference twice, so the
  curly quotes and `&#038;` that `wptexturize` writes display correctly. To
  print a title's allowed HTML, write `{Kses.postContent(post.title)}`, which
  goes through `wp_kses_post`.
- **Links are checked at run time.** WordPress makes the URL, but a filter
  such as `post_link` can return anything. The reader keeps a URL only when
  it passes the rule of typed admin links and `Url.literal`
  (`UrlRule.PATTERN`): it starts with `https://`, `http://`, `mailto:`,
  `tel:`, `sms:`, a single `/`, `?` or `#`, or is a PHP file such as
  `index.php`; it holds only spaces, but none in the host, and the bytes that `esc_url` keeps, and no `%0a`, `%0d`,
  `&#` or `&amp;#`. The limit is 8,192 bytes. For a query, fragment or relative PHP link,
  `/?` must precede the first raw colon. White space around the link is taken away. Anything else is `""`: `javascript:alert(1)`,
  `//other.test/x`, a value such as `/"/other.test/x` or
  `/&#47;other.test/x` that `esc_url` or the browser would turn into
  `//other.test/x`, and a filter result that is `null`, `false` or an array. An object
  that has no text form stops the page with a PHP error. `esc_url` still runs where the markup writes it (ADR-012).
- **Print order.** A list template collects the Loop before its markup
  prints. Output that a `the_content` filter prints stays in place, because
  the content is buffered. Output that `loop_start`, `the_post`,
  `loop_end`, `loop_no_results`, or a title or date filter prints comes
  before the template's markup, inside `<main id="content">`. So a plugin
  that prints after the Loop (`loop_end`) prints before the list, where a
  hand-written theme that prints its list inside the Loop gets it after the
  posts. A template that takes one post (`post:Entry`) runs the Loop itself
  and prints each post's markup in turn, so there `loop_start` output comes
  before the post and `loop_end` output after it, as in a hand-written theme.
  A post's `comments` are buffered like its content, so output that the
  `comment_form` actions print stays inside the comments. The reader reads a
  record's values in the order of the tables above, as a hand-written theme
  prints them: the title before the content, and the comments last. That
  order matters: WordPress loads the first images of the main Loop without
  `loading="lazy"`, and the comments' avatars count among them, so reading
  the comments first would make the post's own first images lazy. A list
  template's record of the request is read after the Loop, and `NotFound`
  runs no Loop, so `loop_no_results` never fires there.

Compile errors at the line that causes them: a slot that is not a
`TemplateSlot` constructor, such as `Home` or `Category`, whose fix names the
slot to use instead, `Index` or `Archive` (`WPHX8013`), a misspelt slot such
as `Singel` (`WPHX8015`, with the slot it is close to), a template slot
written as a variable or an expression (`WPHX8005`), two templates for one
slot (`WPHX8004`), a list template or `FrontPage` that takes one post, or a
`NotFound` function that takes posts (`WPHX8006`), a second record outside a
list template (`WPHX8016`), a list template that takes the record of the
request before the posts (`WPHX8017`), a field that is not one of the values
above (`WPHX8007`, with the nearest name), a field that another place or the
other record reads, such as `pageLinks` in a list, `searchQuery` in an
archive or `pagination` in a post record, whose fix says where to move it
(`WPHX8014`), a field
of another type (`WPHX8008`), a field that is not a required `final` field
(`WPHX8009`), a
stylesheet that is not a `.css` file in an asset root (`WPHX8010`) or that
names it in other letter case (`WPHX7064`),
`Templates.of` outside `templates` (`WPHX8011`), and a function outside the
markup package (`WPHX8012`). The reflaxe.php compile checks each function
against the recorded plan again, as for a plugin's render functions.

### Hand-written templates: `Templates.external`

`Templates.external(slot, path)` fills a slot with a template that stays
hand-written PHP, for example while a theme moves to Haxe one template at a
time:

```haxe
templates: [
    Templates.of(Index, Listing.render),
    Templates.external(Single, "assets/templates/single.php")
]
```

`path` is a string literal: the path, from the project root, of a `.php` file
in an asset root (`assets/` by default; `paths.assetRoots` in
`wordpress-hx.json` lists them), each folder and the file named with its
exact letter case and separated by `/`. The file must be UTF-8 text and not
empty; the build refuses another with `WPHX3301` and writes nothing. wphx
copies it as it is to the slot's file in the theme, here `single.php`, and
WordPress's hierarchy picks it like any other template. The asset roots are
inputs of the build, never its output, so an edit of the file changes the
build's inputs, and no generation writes or removes the file. The copy in
`build/` is wphx's, and the generated-file record lists it as a copy of the
author's file (kind `wordpress.theme.author-file-copy.template-<slot>`), whose
source is the file and which no PHP quality validator names;
`wphx inspect --why build/wordpress/<slug>/single.php` shows it, and
`wphx clean` removes the copy only. A theme whose every template is
hand-written needs no markup package.

**Not checked for escaping.** The file is interop only. wphx runs `php -l` on
it, with the `php` on the PATH, in every build, check and `wphx dev`
generation; a syntax error stops the build with `WPHX3400` and publishes
nothing. The rest of the PHP quality
gate (the formatter, WPCS, PHP compatibility and PHPStan) checks only the
PHP that wphx generates. wphx does not check what the file prints: its
escaping and the values it reads are the author's, as in any hand-written
theme, and it takes no typed record. It calls `get_header()` and
`get_footer()` and writes `<main id="content">` itself, or the skip link of
the generated header goes nowhere. A hand-written template may call
`comments_template()` (`Index` and `FrontPage` show single posts and pages
too when no other template does), so a theme with one also gets the
generated `comments.php` and the `comment-reply` script, as for a template
that reads `comments`.

**Requested by URL.** Every file of a theme has a URL, where PHP runs it
without WordPress. The files that wphx generates answer an empty page there.
wphx does not add that protection to a hand-written file, or report that it is
missing: a template that starts with `get_header()` ends in a PHP error, which
adds a line to the server's log and, on a server that displays errors, shows
the file's path. Start the file with this line, as the generated templates do:

```php
<?php defined( 'ABSPATH' ) || exit; ?>
```

PHP requires `declare(strict_types=1)` and `namespace` to come first: in a
file that has them, write `defined( 'ABSPATH' ) || exit;` after them.

Compile errors at the call: a path that is outside the project (`WPHX8030`,
whose fix is to copy the file into an asset root), not a `.php` file,
outside the asset roots or written with `\` (`WPHX8028`), a file that is
missing (`WPHX8029`), a folder or file named in other letter case than on
disk (`WPHX7064`, which names it as it is on disk; macOS and Windows ignore
letter case by default, Linux does not), a slot that `Templates.of` or
another `Templates.external` already fills (`WPHX8004`), a path that is not
a string literal (`WPHX7008`), and `Templates.external` outside `templates`
(`WPHX8011`). An external `Index` counts as the theme's `index.php`.

### Translations in a theme

A theme's markup functions translate their own text with `tr` and `trn`, as
plugin code does ([Translations](#translations-tr-and-trn)); the `import.hx`
of `wphx new theme` imports them, and its `Listing` writes
`{tr("Nothing here yet.")}`. The text domain is the theme's slug, which
`style.css` names as its `Text Domain`:

```haxe
<h1 class="posts__title">{tr("Latest writing")}</h1>
<h1 class="posts__title">{tr('Results for ${request.searchQuery}')}</h1>
<p class="post-summary__meta">{tr('No. ${post.id}, ${post.date}')}</p>
```

```php
'<h1 class="posts__title">' . \esc_html( \__( 'Latest writing', 'quiet-press' ) ) . '</h1>'
```

What is translated:

- the text of the markup functions that goes through `tr` and `trn`. A text
  can hold the `String` and `Int` values of a record (`title`, `date`, `id`,
  `postClass`, the site's `name` and `description`, `searchQuery`) and the
  number of posts (`posts.length`). The HTML values (`content`, `comments`,
  `pageLinks`, `thumbnail`, `pagination`, `archiveTitle`, `customLogo`, a
  menu) and the links (`link`, `homeUrl`) go in the markup next to the text;
  one inside a text is a compile error (`WPHX7865`). Server HXX escapes what
  `tr` gives, so a `<b>` or `&` in a translation shows as text;
- the texts that wphx generates: the skip link of `header.php` ("Skip to
  content"), each menu location's description, which labels its `<nav>`, and
  the number of comments ("%s comment", `_n`, so WordPress picks the plural
  form of the site's language) and "Comments are closed." of `comments.php`;
- the theme's name and description, which WordPress translates from the
  same file where it shows them (`WP_Theme::display()`, as Appearance >
  Themes does).

How WordPress loads them: the theme does not call `load_theme_textdomain()`.
WordPress 7.0 calls it for each active theme itself, through
`WP_Theme::load_textdomain()`, before it includes the theme's `functions.php`
(`wp-settings.php`), and since 6.7 that function only adds the theme's
`languages/` folder as one more place to look
(`WP_Textdomain_Registry::set_custom_path()`). `_load_textdomain_just_in_time()`
then loads a theme's translations from
`wp-content/languages/themes/<slug>-<locale>.l10n.php` or `.mo`, where
WordPress.org language packs put them, the first time a text of its domain is
translated, which in a generated theme is on `after_setup_theme` (the menu
descriptions of `setup()`) or later. WordPress 7.0 reads the `.l10n.php` file
before a `.mo` file of the same name.

What is not translated or not provided:

- wphx puts no translation files in the theme's `languages/` folder, the
  other place WordPress looks; the check installs its translation in
  `wp-content/languages/themes/` only;
- wphx writes no `.pot` file: run `wp i18n make-pot` on the built theme;
- literal text in markup that does not go through `tr`, and markup inside a
  translation: a sentence with a link in it is translated in parts, the link
  between them;
- the theme's name and description and the menu descriptions are written as
  plain literals, not with `tr` (`tr` there is `WPHX7008`): WordPress and the
  generated PHP translate them;
- WordPress's own texts in a theme, such as the comment form's, the
  pagination's and an archive title's "Category:", which come from
  WordPress's translation of the site language;
- `comments.php` uses the same comment count text for every theme; its
  wording is not the author's.

`scripts/scaffold/test-theme.py` runs `wp i18n make-pot` (WP-CLI 2.12.0,
pinned in `docker/images.lock.json`) on the built Quiet Press and requires
exactly the fourteen messages and five `translators:` comments written in the
test, and no warning about a missing comment. It then puts a hand-written
Slovenian translation (`packages/cli/test/theme/languages`, in the
`.l10n.php` format) in `wp-content/languages/themes/` and an empty Slovenian
core translation in `wp-content/languages/`, without which WordPress does not
let a site use the language, and sets the site language to Slovenian. On the
front page, a post, a search and the 404 page it requires the translated skip
link, menu labels and the template texts of those pages ("All writing" and
"Comments are closed." are checked only to have a translation, since none of
those pages shows them), a `<b>` and `&` of a translation shown
as text, and "3 komentarji", the form that Slovenian's plural rule gives for
three (the English rule would give "3 komentarja"). It requires the theme's
translated name and description, the same HTML on each page as the
hand-written twin, whose text domain is the theme's, and no
`_doing_it_wrong` report: the observer records the report of a translation
loaded too early, which the test causes once on purpose to see it recorded.
`packages/cli/scripts/test-project-api.py` compiles a theme's markup through
reflaxe.php and requires the gettext calls written by hand, `trn`'s `_n` with
the number of posts among them (`trn` is not rendered in WordPress here), and
checks the `WPHX7865` errors for pagination, content, a link and a link that
may be null in a text.

### What wphx generates

`wphx build` writes `build/wordpress/<slug>/` and `dist/<slug>.zip`, whose one
top folder is `<slug>/`, as Appearance > Themes > Add New Theme > Upload Theme
expects. The theme holds:

- `style.css`: the theme header (`Theme Name`, `Description`, `Version`,
  `Author`, `License`, `License URI` for a known license, `Text Domain`,
  `Requires at least: 7.0`, `Requires PHP: 7.4`, `Tested up to: 7.0`,
  `Update URI`) and the rule that hides the skip link
  until it has the keyboard focus;
- `functions.php`: the functions `setup()`, which turns on `title-tag`,
  `automatic-feed-links`, HTML5 markup for core's comment form and list,
  search form, gallery, caption and navigation widgets, the
  declared supports, and registers the menu locations, and `enqueue()`, which enqueues `style.css` and
  then the stylesheet, in the theme's PHP namespace and added on
  `after_setup_theme` and `wp_enqueue_scripts`;
- `header.php`, which `get_header()` loads: the doctype, `<html>` with
  `language_attributes()`, the charset and viewport `<meta>` elements,
  `wp_head()`, `<body>` with `body_class()`, `wp_body_open()`, a skip link to
  `#content`, and the header markup;
- `footer.php`, which `get_footer()` loads: the footer markup, `wp_footer()`,
  and the closing `</body>` and `</html>`;
- one template per slot, such as `single.php` or `404.php`: `get_header()`,
  `<main id="content" class="site-main">` around the markup, and
  `get_footer()`. A function that takes one post runs inside
  `while ( have_posts() ) : the_post();`;
- `comments.php`, when a template reads `comments` or the theme has a
  hand-written template: what `comments_template()`
  loads, WordPress's own comment list (`wp_list_comments()`), comment
  navigation and `comment_form()`, under a heading with the number of
  comments, and nothing for a post that needs its password or that takes no
  comments and has none. `functions.php` then also enqueues `comment-reply`
  on a post that takes threaded comments;
- `includes/TemplateLocals.php`, the reader above, and
  `includes/autoload.php`, which loads the reader and each markup class when a
  request first uses it;
- `includes/markup/`: the reflaxe.php classes of the markup package;
- `css/<name>.css`: the stylesheet as it is, when `stylesheet` names one. It
  is optional and hand-written; typed design tokens and generated CSS are
  `wordpresshx-sdk-084`;
- the slot's file, such as `single.php`, for each `Templates.external`: the
  author's file as it is;
- `third-party-licenses.txt`: the license of each project whose code is in the
  theme.

WordPress's template hierarchy picks the template for each request. The theme
adds no `template_redirect` hook, no template resolver,
and no HXX parser or runtime; its PHP passes the same quality gate as a
plugin's. A theme whose markup calls `toUpperCase` or `toLowerCase` has one
`template_include` filter: on a PHP without mbstring it answers each page with a
message ([Site requirements](#site-requirements-mbstring-and-utf-8)).

### What is checked

`packages/cli/scripts/test-project-api.py` checks the compile errors above and
the recorded plan of a theme, in its `content` part, which `haxe
(project-api)` runs. `packages/hxx/scripts/test-server.sh` checks that
server HXX writes `PostContent` and `TemplateTagHtml` as they are and refuses
them in an attribute, as `ServerMarkup`, from a string, from code that skips
type checking and from a native declaration. `scripts/scaffold/test-theme.py`, the `theme` lane of
`scripts/scaffold/test-production.sh` (`haxe (scaffold-theme)` in CI), builds
the theme in `packages/cli/test/theme`, which fills every slot. It compares
the fourteen generated files with goldens reviewed by hand, the folder and the
ZIP with a hand-written list, and a second build's ZIP bytes with the
first's. It rewrites the theme plan with a project macro nine ways (a `*/` in
the name, `Index` given one post, an unknown field, the search query in an
archive's record of the request, a record of the request for the footer and
for `single.php`, two parameters of one name, the featured image without
`post-thumbnails`, and a menu location that no record reads) and requires
`WPHX3301` and nothing written. It puts
`SettingsPage.url(Site)` and then `PostTypes.newUrl(Site)` in the footer's
markup and requires `WPHX7327` and `WPHX7980`: a theme has no settings pages
or post types of its own. The
reflaxe.php compile's check of a rewritten plan is a compile-negative case of
`test-project-api.py` (`WPHX7005`). `scripts/scaffold/test-theme-url-rule.py`
runs the generated reader's URL check in PHP over 137 URLs and 4 values that
are not strings, and requires the results written by hand;
`Url.literalRejection`, in Haxe, must admit, of the 134 that a Haxe
string can hold, exactly those that stay unchanged.
In WordPress 7.0 `test-theme.py`:

- installs the ZIP with `Theme_Upgrader`, with ZipArchive and with PclZip;
- activates it with no theme error and reads its header values;
- checks that the hierarchy picks `front-page.php` for the front page (the
  latest posts, their second page, and a static page), `single.php` for a
  post, for a post of another public post type and for the second page of a
  post split with `<!--nextpage-->`, `page.php` for a page, `search.php` for
  two searches, `archive.php` for a category, its second page and an author,
  `404.php` for a missing post (status 404), and `index.php` for the page of
  posts, with each expectation written from WordPress's documented hierarchy;
- compares each of these pages' HTML with the same request served by Quiet
  Press Twin, the theme written by hand in PHP
  (`packages/cli/test/theme/twin`);
- checks hand-written fragments: a `<script>` title and a search for markup
  as text, curly quotes as single references, the skip link,
  `<main id="content">`, the pagination of two posts a page, the post classes
  of posts and pages, the page links of a post of two pages, a post's three
  comments with avatars, its comment form and the `comment-reply` script, no
  comments section on a post closed to comments, an archive's title, the empty
  results of a search, the post's first image not lazy-loaded although the
  avatars come after it, and `the_content` run once on a post or a page and
  never on a list;
- checks hostile links: a `javascript:`, a `//host`, a `/"/host` and a
  `/&#47;host` permalink, and a `javascript:` home URL, give `href=""`,
  where the twin's `esc_url` writes `//host` for the second and third and
  keeps the reference of the fourth (as `&#047;`), which the browser decodes
  to `/`;
- gives each URL that `test-theme-url-rule.py` lists as admitted to WordPress's
  own `esc_url`, and requires Chromium to resolve the link to the kind written
  there by hand: a path of the site, a fragment, the origin of an http(s)
  URL, or no link for `https://`, which has no host. The check also gives WordPress six refused URLs.
  Chromium must observe three links to another host and three empty links.
- checks where `loop_start`, `loop_end` and `loop_no_results` output lands;
- checks menus, the logo and a featured image: with no menu assigned, the
  primary location writes nothing and the footer location its fallback, the
  pages; with a menu "Main" assigned to the primary location and a logo and a
  featured image set, as Appearance > Menus, Customize and the editor do,
  the front page, a post and the 404 page show them, each in the same HTML as
  the twin's `wp_nav_menu()`, `the_custom_logo()` and `the_post_thumbnail()`;
- runs the Theme Check plugin of WordPress.org's theme review (20260901,
  downloaded through `scripts/ci/fetch.sh` and checked against its pinned
  SHA-256) against the installed theme, and requires exactly the REQUIRED
  and WARNING items listed in the limits below;
- checks what WordPress registered for the generated theme and the twin on
  `after_setup_theme`: both menu locations with their descriptions, the
  supports, and HTML5's list, which rendering alone does not show;
- checks that `WP_DEBUG` reports no notice;
- runs `wp i18n make-pot` on the theme and checks it in Slovenian, as
  [Translations in a theme](#translations-in-a-theme) describes;
- runs axe-core 4.10.2 in Chromium on the front page, with its pagination,
  menu and logo, and a post, with its featured image, comments and comment
  form, at 1280 and 390 pixels: no finding, the skip link
  on the first Tab, no sideways overflow, and the landmarks in the order
  header, main, footer;
- replaces the theme, as the upload screen's "Replace installed with
  uploaded" does, with a build of Quiet Press whose `single.php` is the
  twin's file with one marker comment (`packages/cli/test/theme/external`,
  through `Templates.external`); checks that the build copied the file as it
  is, kept `comments.php` and `functions.php` as their goldens, and recorded
  the copy as a copy of the author's file with no PHP quality validator (also
  through `wphx inspect --why`), outside the PHP quality gate's files; that a
  plan rewritten by a project macro five ways (the copy's source in the
  build's output, outside the asset roots through `..`, a `.css` file, a
  missing file, and a slot that a generated template fills) is refused with
  `WPHX3301` and nothing written; and that the hierarchy picks
  the copied `single.php` for every post request, whose HTML is the twin's
  with the marker, while every other page still equals the twin's;
- edits the hand-written file and finds the edit in the next build's copy and
  the file untouched by the build; gives it a syntax error and requires
  `WPHX3400`, naming the file, and nothing written; and finds the file kept by
  `wphx clean`; and builds a theme whose only template, `Index`, is
  hand-written, without a markup package, into a folder written by hand, and
  refuses an empty and a Latin-1 hand-written file with `WPHX3301`;
- runs the commands of the page
  [Write a classic theme](../../docs/themes.md) as they are
  written, with this wphx as `wphx` (`wphx new theme`, `wphx build`, `npm
  test`); installs the new theme's ZIP, activates it with the header values
  written in the test, and checks that the hierarchy picks its `index.php`,
  `single.php` and `page.php` (and `index.php` for the 404 page), with
  hand-written fragments and no notice; requires Theme Check's same REQUIRED
  and WARNING items; and runs the same axe-core and layout checks;
- deletes the theme and finds its folder gone.

"Visual" here means only the overflow and landmark checks: CI keeps the
screenshots for a reviewer, and nothing compares them.

Limits:

- no slots for `home.php`, `singular.php`, `category.php` and the other
  specific archive files, `attachment.php`, a page template, or a post type's
  or term's own file: WordPress falls back to the slots above for them
  (`wordpresshx-5uw` adds a plugin's post types and taxonomies);
- post fields are only those above: no excerpt, author or terms, and no request values but the three above;
- `comments.php` is generated and writes core's comment list and form as they
  are: its markup is not the author's, and `wp_list_comments()` takes no
  arguments from the theme;
- a template reads only the values of its own slot: `Index`, when WordPress
  falls back to it for an archive or a search, cannot read `archiveTitle` or
  `searchQuery`, and `FrontPage` with a static front page cannot read that
  page's `pageLinks` or `comments`;
- `postClass` is `get_post_class()` without the theme's own classes, so a
  `post_class` filter gets no class names from the theme, and a class written
  before it in markup is not removed when WordPress adds it too;
- `TemplateTagHtml` has no members, so markup cannot test whether it is
  empty, for example to leave out a heading when there is no pagination;
- the run-time URL check covers the record's `link` and `homeUrl` only: links
  inside `TemplateTagHtml`, such as a comment's permalink, are core's, escaped
  with `esc_url` alone, as in a hand-written theme;
- CSS is hand-written: no design tokens or generated CSS
  (`wordpresshx-sdk-084`);
- `functions.php` enqueues the parent theme's `style.css`, so a child theme
  enqueues its own. The handles to depend on are `wphx-<slug>-base` for
  `style.css` and `wphx-<slug>-theme` for the theme's `stylesheet`;
- there is no `get_template_part()`: templates share markup through ordinary
  Haxe functions of the markup package, which the compiler checks like any
  other call, instead of a file name and an untyped `$args` array;
- Theme Check reports three REQUIRED items and one WARNING. For the WordPress.org directory a theme needs a `readme.txt` with a copyright notice, a `screenshot.png`, and no `Update URI` header. wphx cannot add or remove these yet, so the ZIP must be edited by hand (`wordpresshx-sdk-083.9`). wphx writes `Update URI: false` on purpose, so that
  WordPress never offers a directory theme of the same slug as an update of a
  theme installed from its ZIP. Theme Check (20260901) also reports
  eighteen RECOMMENDED items, such as `Theme URI`, a custom header and
  background, an editor style, block patterns and the `.alignleft` style
  classes, which it prints but does not compare;
- menus are read only in the records of the header, the footer and
  `NotFound`, with `wp_nav_menu()`'s other arguments (depth, classes, walker)
  left at WordPress's defaults;
- `CustomLogo` takes no size or flex options, and the theme registers no image
  size, so its stylesheet must size `.custom-logo` and the featured image
  (`.wp-post-image`); there is no custom header or background, editor style,
  or block patterns;
- no widgets or sidebars;
- a hand-written template (`Templates.external`) gets `php -l` only: what it
  prints, its escaping and the values it reads are not checked, and its
  syntax is checked with the PHP on the PATH, not against `Requires PHP:
  7.4`; a slot's file is the only file it can replace, so a hand-written
  `comments.php`, `header.php`, template part or page template cannot be
  kept;
- no typed slots for a plugin's post types and taxonomies
  (`wordpresshx-5uw`);
- no theme hooks (`wordpresshx-c9v`);
- the theme is checked on PHP 8.4 only, although its header says
  `Requires PHP: 7.4`.

A child theme's overrides of the generated templates are not tested. A
theme's translations are tested in one language, Slovenian, from
hand-written files. `wphx dev` builds and publishes a theme on each save, but starts no
WordPress site for it (`wordpresshx-khj.1.213`): upload the ZIP to a site of your own. This is not tested.

## The plugin plan

`WordPress.plugin` runs in the stock Haxe typing compile and writes what it
collected to a JSON file, the plugin plan (`wordpress-hx.plugin-plan.v30`).
`wphx` reads the plan, checks it again, and emits the PHP from it. The
packaged compile-time API holds the shared parts, so the macro and the reader
cannot drift apart:

- `project-api/wordpresshx/plan/PluginPlan.hx` holds the plan types. They
  describe WordPress semantics (hooks, routes, settings, post types and
  their meta, blocks, editor entries, the lifecycle callbacks) and
  import nothing from the PHP compiler; the `php` options are the only
  target-specific values. The macro collects into these types, and the CLI
  emitters read them (`src/wordpresshx/cli/project/PluginPlanTools.hx` adds
  the shared queries, such as `plan.callbacks()`).
- `project-api/wordpresshx/plan/PluginPlanCodec.hx` defines the JSON once.
  Each plan type has one record that names each field with its codec; the
  macro writes the plan with it in the Haxe interpreter and `wphx` reads it
  with it in Node. Reading checks shape only.
- `project-api/wordpresshx/plan/PluginPlanRules.hx` holds the WordPress rules
  for plan values (slugs, option names, display text, REST paths, the
  `Update URI`), and `PhpTargetRules.hx` the PHP emitter's rules (superglobals,
  adapter method names, the namespace). The macro reports a broken rule at
  the source; the reader (`PluginPlanReader`) applies the same rules again,
  because a project macro can rewrite the plan file.
- The PHP side derives the plugin header and the PHP namespace from a plan in
  `src/wordpresshx/cli/project/PluginPhpTarget.hx`.

To add a capability to the plan:

1. Add the field or type to `PluginPlan.hx`, and one `r.field(...)` line to
   its record in `PluginPlanCodec.hx`. The compiler then reports every place
   that builds a value of the type without the new field.
2. Collect it in `WordPress.hx` and report a broken rule there with a
   positioned error. Put a rule that the reader must apply again in
   `PluginPlanRules` (or in `PhpTargetRules` when only the PHP emitter needs
   it), and call it from both sides.
3. Recheck it in `PluginPlanReader.hx`, in the order the plan's sections
   depend on each other, and emit it from the PHP adapters.
4. Update the hand-written plans in `test/project-api/expected/` and add a
   tamper case to the scaffold test that refuses a rewritten value.
   `scripts/test-project-api.py` reads and writes every expected plan with the
   codec in Node and in the Haxe interpreter and requires the macro's exact
   bytes.

The project API is packaged as one resource per module, named
`wordpresshx-project-api/<path>` in `profiles/wphx.hxml`; `wphx` writes every
such resource, so a new module needs only its `-resource` line. The SDK owns
the `wordpresshx` package: a project module in it, below a source or test root
or the project root, is refused (`WPHX3302`), because it could replace a
standard-library class inside the API modules. The published
`.wphx/plugin-plan.json` in the build output is a separate summary of the
plan, written by `PluginEmitter`.

## PHP error handling

A WordPressHx plugin leaves PHP's error settings to WordPress, as other
plugins do. WordPress sets `error_reporting()` in `wp_debug_mode()`: every
error with `WP_DEBUG` on, and no notices or deprecations with it off. Core
installs no error handler, so PHP's standard handler logs or shows each
reported error, and the code continues.

Stock Haxe's PHP runtime would change both. The first call into the private
runtime loads its `php\Boot` class. Unless an error handler is already
installed, `Boot` sets `error_reporting(E_ALL & ~E_DEPRECATED)` and installs a
handler that throws `ErrorException` for every warning and notice. Before this
was fixed (`wordpresshx-khj.1.43`), on a site without such a handler:

- notices came back with `WP_DEBUG` off;
- every later warning or notice in the request, from any plugin, theme or
  core, was a fatal error. This included the `_doing_it_wrong()` notices that
  the generated adapters raise with `WP_DEBUG` on.

So the generated file that starts the runtime, `includes/runtime.php`,
defines `HAXE_CUSTOM_ERROR_HANDLER` as true before it registers the class map;
the loader and `uninstall.php` both go through it. It does
this only when the constant is not defined yet. Stock Haxe's `Boot` reads this
constant and then leaves error handling to the host. A PHP constant applies to
the whole request:

- Several WordPressHx plugins define the same value. The first one that loads
  defines it.
- Another stock Haxe PHP program that boots later in the same request also
  leaves error handling to WordPress. It already does this whenever another
  plugin has installed a handler first.
- A site that defines the constant itself, for example as `false` in
  `wp-config.php`, keeps its value.

A PHP warning in private Haxe code is therefore an ordinary PHP warning, as in
any plugin, and not a Haxe exception. For example, `sys.io.File.getContent`
on a missing file returns `false` with a warning and does not throw. The
generated adapters do not depend on warnings that become exceptions. They
check each value with `is_string`, `is_int`, `is_bool` or `is_array`, or read
it with `??`, before they use it.

`scripts/scaffold/error_probe.py` checks this in WordPress 7.0, in two lanes:
the private runtime lane of `test-plugin-production.py` (two WordPressHx
plugins and their hook callbacks) and `test-plugin-settings.py` (a sanitize
callback, a REST route, a dynamic block and a filter). After each step, a
must-use plugin raises an `E_USER_WARNING`, an `E_USER_NOTICE` and an
undefined-array-key warning. This runs with `WP_DEBUG` off and on, with the
plugins active and with no plugins. `error_reporting()`, the error handler,
and what PHP logs and shows must be the same as WordPress documents. Each
private runtime must have booted.

Limits: the checks run WordPress through PHP's command line, not through a
web server. `Boot` also sets the multibyte encoding; see the next section.

## Site requirements: mbstring and UTF-8

A plugin with hook callbacks, REST routes or settings callbacks runs them in
its private runtime, which is stock Haxe PHP. That runtime needs two things
from the site:

- **The PHP mbstring extension.** Stock Haxe compiles `String` methods to
  mbstring functions: `length` to `mb_strlen`, `substr` and `charAt` to
  `mb_substr`, `toUpperCase` to `mb_strtoupper`, and `String.fromCharCode`
  to `mb_chr`. WordPress 7.0 itself requires only the json and hash
  extensions.
- **UTF-8 as the site encoding** (the `blog_charset` option, which is UTF-8
  on every site that WordPress installs). These mbstring calls pass no
  encoding, so they use PHP's internal encoding. WordPress sets that encoding
  from `blog_charset` in `wp_set_internal_encoding()`, just after it loads
  the plugin files. When the first private class loads, `Boot` calls
  `mb_internal_encoding('UTF-8')` for the whole request. On a UTF-8 site this
  changes nothing.

Before this was fixed (`wordpresshx-khj.1.44`), a WordPressHx plugin did not
check either one:

- On a site whose `blog_charset` was ISO-8859-1, `mb_internal_encoding()` was
  ISO-8859-1 at `plugins_loaded` and UTF-8 after the plugin's `init`
  callback, for every later plugin, theme and core function.
- On a PHP without mbstring, the first callback into Haxe (here `init`, on
  every request) stopped with "Call to undefined function
  mb_internal_encoding()".

Setting the old encoding back after `Boot` does not help. The runtime's
strings would then use the site's encoding: `"Café ☺".length` is 9 and not
6, and `toUpperCase` and `charAt` break UTF-8 characters.

So the generated file that starts the runtime, `includes/runtime.php`,
first checks that PHP has the mbstring extension with `mb_internal_encoding`,
and that the site encoding is UTF-8. The loader, `includes/autoload.php`, and
`uninstall.php` both start the runtime through that file. For the encoding it
uses WordPress's own rule from `wp_set_internal_encoding()`: an
empty or missing `blog_charset` counts as UTF-8, and otherwise
`is_utf8_charset()` must accept it (it accepts `UTF-8` and `UTF8` in any
case). If either check fails, the plugin does not start. The runtime file
defines no constant or class map, the plugin registers none of its
hooks, and no Haxe code runs, so the request is the same as without the
plugin. Deleting the plugin then still deletes its settings options, but
skips its `onUninstall` callback (see [Uninstall](#uninstall)).
The plugin says why, with one of these messages:

- `<Name> (<slug>) cannot run: it needs the PHP mbstring extension.`
- `<Name> (<slug>) cannot run: it needs UTF-8 as the site encoding (the blog_charset option).`

It shows the message in three places:

- **At activation.** The plugin stops its own activation with `wp_die()`.
  The Plugins screen shows the message on a WordPress error page with a
  Back link, and the plugin stays inactive.
- **On admin screens.** If the plugin was activated before the site changed,
  users who can activate plugins see the message in an error notice. The
  notice uses `all_admin_notices`, so it appears on site, Network Admin and
  user admin screens.
- **In the PHP error log**, after the code `WPHX5207`: on admin requests,
  while WordPress activates the plugin, and under WP-CLI. Front-end, REST and
  cron requests log nothing. Otherwise a plugin that does not start would add
  one line per plugin to the error log on every page view, where nobody can
  act on it.

Every plugin with a private runtime that is built with this check tests the
same site state, so all of them start or none does. A plugin without a
private runtime, or one built before this check, does not test anything. The
checks use the site's own setting, so a plugin does not start on a site whose
`blog_charset` is not UTF-8 even if its code handles only ASCII text.

The generated adapters need neither check. They test values with
`is_string`, `is_int`, `is_bool` and `is_array`, compare strings byte by
byte, check REST path strings with `wp_is_valid_utf8()` (which WordPress
provides without mbstring too), and escape output with `esc_html`,
`esc_attr` and `esc_url`, which use `blog_charset`. A plugin's markup package
(server HXX compiled by reflaxe.php) does not use the internal
encoding, because its PHP names UTF-8 in each call. Its `String.length` counts
characters with `preg_split('//u')`, and `substr` and the like use `mb_substr`
and `mb_strlen`, which WordPress provides without mbstring too. Only
`toUpperCase` and `toLowerCase` need the extension: they become
`mb_convert_case`. A plugin with only blocks and a markup package has no
private runtime. When its markup calls one of these two, its
`includes/runtime.php` checks for the extension, and without it the plugin
does not start and gives the mbstring message in the same three places.

A theme whose markup calls one of these two checks in `functions.php`. On a
PHP without mbstring:

- users who can switch themes see the message in an error notice on admin
  screens. A theme writes nothing to the error log;
- each page that uses a template answers with status 503 and the message, also
  to visitors, until you add the extension or switch to another theme;
- the rest of the theme loads: its menus and supports stay, and feeds, REST and
  admin requests, which use no template, are not stopped.

This stops every template of the theme, also one whose markup calls neither
method, and the pages that show an embedded post. The theme does not switch
itself back: in WordPress's `after_switch_theme` that would empty the widget
areas of the theme before it. Pages that call `get_header()` without a
template, such as `wp-signup.php` on a multisite, stop with an error only if
the header or footer markup itself calls one of the two methods.

A theme or plugin whose markup calls neither has no check and needs no
extension. In WordPress 7.0 with `mb_convert_case` disabled,
`test-plugin-markup.py` runs a plugin of each kind, and `test-theme.py` a theme
that calls `toUpperCase`.

`scripts/scaffold/error_probe.py` (`check_requirements`) checks this in
WordPress 7.0, in the private runtime lane of `test-plugin-production.py`,
with two WordPressHx plugins active. It runs two sites: one whose
`blog_charset` is ISO-8859-1, and one whose PHP has no
`mb_internal_encoding`. On each site:

- WordPress loads, and neither private runtime boots;
- every step returns what it returns without the plugins, and an ordinary
  must-use plugin reads the encoding that WordPress set (ISO-8859-1, or none)
  after each step;
- the loader constant `HAXE_CUSTOM_ERROR_HANDLER` is not defined, and
  `spl_autoload_functions()` is the same as without the plugins;
- an administrator sees both notices, once each, on a site, a network and a
  user admin screen;
- a front-end request logs nothing, and an admin request logs both
  `WPHX5207` messages;
- activating a plugin stops with its message, logs it once, and the plugin
  stays inactive; activating it again on a UTF-8 site with mbstring succeeds.

Then it deletes `blog_charset`, and both plugins must start and pass the
error-handling check as on a UTF-8 site. The same lane, and
`test-plugin-settings.py`, require the encoding to stay UTF-8 in every step
on a UTF-8 site, and the loader constants and class maps to be in place.

Limits:

- The official PHP image builds mbstring into PHP, so the lane removes only
  `mb_internal_encoding` with `disable_functions`. Removing every mbstring
  function would stop WordPress 7.0 itself, which picks its UTF-8 functions
  with `extension_loaded('mbstring')`. A run by hand on a PHP 8.4 built
  without mbstring (Alpine `php84` and `php84-mysqli`) showed the same
  result: WordPress loads, no runtime boots, and the notices and the
  activation message appear. CI does not run that PHP.
- The Plugins screen check was made by hand over HTTP; the lane calls
  `activate_plugin()` directly, and makes a request an admin request by
  defining `WP_ADMIN` before WordPress loads, as `wp-admin/admin.php` does.
  No check runs WP-CLI.
- If other code changes the internal encoding after WordPress sets it, the
  first callback into a private runtime sets it back to UTF-8.
- The messages are in English and not translated.

## Installable plugin ZIP

`wphx build` writes `dist/<slug>.zip` next to the plugin folder
`build/wordpress/<slug>/`. A site owner installs it like any other plugin ZIP,
through Plugins > Add New Plugin > Upload Plugin. The server needs no Haxe,
Node, Composer, or build step. WP-CLI's `wp plugin install <zip>` uses the same
WordPress installer, but this repository does not test it.

The ZIP has one top-level folder, `<slug>/`, which WordPress uses as the plugin
folder name. It holds exactly the files of the published plugin folder:

- `<slug>.php`, the main file with the plugin header;
- `uninstall.php`, when the plugin has settings or an uninstall callback
  (see [Uninstall](#uninstall));
- `includes/`, the public PHP: bootstrap, autoloader, the file that starts
  the private runtime (`runtime.php`), and the hook, REST, settings, and
  markup adapters and classes;
- `private/wordpresshx/`, the compiled Haxe classes of the private runtime, its
  class map, and `runtime-manifest.v2.json`, the inventory that ADR-018 puts in
  every plugin;
- `blocks/<name>/block.json` for each block, with its `style.css` when it has
  one, and `editor/editor.js` with `editor/editor.asset.php`, the one editor
  script of all the plugin's blocks, when the plugin declares blocks;
- `editor/extensions.js` for editor entries and, for front-end views, either
  `view/view.js` or `view/shared.js` and one `view/block-<name>.js` per
  block with a view, each with its asset file;
- [`readme.txt`](#preparing-a-plugin-for-wordpressorg) if you supply one in an
  asset root, and
- `third-party-licenses.txt`: the license that your declaration names, and the
  license text of each project whose code is in the plugin. WordPressHx is
  always there (GPL-2.0-or-later), because `wphx` writes a part of the PHP. A
  plugin with Haxe functions has parts of Haxe's standard library (MIT). A
  script for the browser adds Genes and webpack's module loader (both MIT), and
  the npm packages that it uses. A theme's ZIP has the same file.

If your own code is under another license than the GPL and that license asks for
its text or your copyright line in every copy, the ZIP does not have it yet: the
file names only the license.

`wphx` sets no limit on the size of a plugin's PHP.

Everything that the plugin does not need at run time stays out:

- the build state in `build/wordpress/.wphx/` and `_GeneratedFiles.json`;
- the reproducibility report, which stays beside the ZIP as
  `dist/wordpress-hx-build.json`;
- the [typed client](#calling-the-routes-from-typescript) of the REST routes,
  in `dist/<slug>-client/`;
- Haxe source and tests;
- the source maps of the scripts and the PHP, in `dist/<slug>-source-maps/`, which
  [`wphx trace`](#the-haxe-line-of-an-error-in-the-browser) reads; and
- any file that wphx does not own.

The ZIP is made from the same in-memory generation that the build publishes,
not by reading the build folder, so a `.DS_Store` or a hand-copied file in
`build/wordpress/<slug>/` never gets into it. There is no separate package
step, so the ZIP cannot be built from a missing or stale build.

### What a ZIP takes from your project

A ZIP is public. These parts of a plugin or theme project reach it as text
that anyone can read:

- strings in the Haxe code that the build keeps, on the server and in the
  editor, and a value that a macro of yours reads from the environment or from
  a file and puts in the code;
- the doc comments (`/** */`) of server classes, their methods and fields: yours,
  and those of any other library in your source roots, which can hold a licence
  notice. Those of Haxe's own library and of `wordpresshx.api` stay out. `//`
  and `/* */` comments, and all comments in editor and markup classes, stay
  out, except the `translators:` comments of `tr` and `trn`;
- the stylesheets that `style` and `stylesheet` name, and the templates that
  `Templates.external` names, whole, with their comments.
- For plugins, the entire `readme.txt` directly inside an asset root. Keep
  private notes under another name.

Nothing else in an asset root or source folder is copied: an `.env`, a key file
or a stylesheet that no declaration names stays out. `wphx build` does not look
for secrets in what it copies or compiles. Keep them out of the code, and read
them on the site at run time, for example from a setting.

Before you publish a plugin, you can look for a forgotten key with
[Gitleaks](https://github.com/gitleaks/gitleaks), which you install yourself.
This was tested with version 8.30.0:

```console
wphx build
gitleaks dir build/wordpress/<slug> --redact --verbose
```

It ends with status 1 when it finds something, and prints the file, the line
and the rule, but not the secret. Scan the built plugin, and not only your
repository: a value that a macro reads from the environment is only in the
build. Of a ZIP, Gitleaks reads nothing unless you add
`--max-archive-depth 1`.

A scan without findings is no proof. Gitleaks knows the usual forms of keys and
tokens, and not a password in a sentence. It also misses a key:

- in a file whose name or type it skips, such as `*.svg`, `bootstrap.js` or an
  image;
- on a line with the comment `gitleaks:allow`; and
- where it cuts a long file in parts. In a file of more than about 100 kB
  without blank lines, such as a large minified script, a key that lies across
  a cut is not found.

### How the ZIP is written

Two builds of the same project give the same bytes. Entries are sorted by
their paths' code units (not by locale), compressed with deflate, dated
1980-01-01, marked as regular Unix files with mode `0644`, and have no extra
fields or comments. A file that compression does not make smaller is stored as
it is. So the ZIP writer takes nothing from the machine that
builds it: the order, dates, modes and compression of the entries do not
depend on zlib, the time zone, file times, permissions or directory order. The
bytes of each entry come from the compilers and bundlers that build the
plugin; the checks below compare those. The ZIP contains no machine paths or
user names.

`wphx` has its own small compressor (`Deflate.hx`) because Node's does not
promise equal bytes: it is the zlib that Node was built with. Fedora 42's Node
22.22.0, which `wphx` supports, uses another zlib than the Node of nodejs.org,
and at level 9 it compresses Recipe Cards to other bytes. For Recipe Cards our
result is less than 1% larger than that of nodejs.org's Node at level 9. The bytes
that our compressor writes are part of the format `zip32-deflate-v1`, which
`dist/wordpress-hx-build.json` names. `packages/cli/test/deflate` reads its
output back with zlib and with Python.

What the tests show:

- on one machine, two projects build to the same bytes
  (`scripts/scaffold/test-plugin-production.py`);
- on Linux, Recipe Cards builds to the same bytes on Node 22.17.0, 24.24.0 and
  26.1.0 (`scripts/examples/test-node-range.py`, see
  [Node and npm versions](#node-and-npm-versions));
- across machines, the `cross-platform` CI jobs build Recipe Cards on
  ubuntu-24.04 (x86_64, ext4, UTC, `C.UTF-8`) and on macos-15-intel (x86_64, APFS,
  time zone `Pacific/Chatham`, locale `de_DE.UTF-8`), both on Node 22.17.0,
  and `scripts/examples/test-cross-platform-build.py` requires every file of
  `build/` and `dist/`, the ZIP among them, to have the same bytes.
  The two records must name the same Git tree, because a digest is evidence
  only for the source it was built from: in a pull request, CI builds the
  merge with `main`, not the head of the branch.

Windows builds are not compared, and no other project is compared across
platforms. Both CI legs run as the same user and place the project at the
same path relative to the checkout, so they would not show a user name or a
relative path in the output; `scripts/scaffold/test-plugin-rest.py` looks for
the user name and machine paths in a plugin ZIP.

You can delete built files. When `dist/`, or a file of the plugin in `build/`,
is gone, the next `wphx build` writes it again. The record of the built files
is `build/wordpress/_GeneratedFiles.json`. When you delete that too, such as
with `rm -rf build`, delete `dist/` as well: without the record wphx does not
know that the ZIP is its own, and stops with the message below.

A built file that you changed is different: `wphx build`, `wphx check` and
`wphx clean` stop with exit status 3, name the file and leave it as it is. Make
the change in your Haxe code, then delete the file and build again.
`packages/cli/scripts/test-changed-output.py` checks each of these cases.

If a file that wphx does not own is already at `dist/<slug>.zip`, the build
stops before it publishes anything and leaves that file as it is:

```text
wphx WPHX3306 [ownership-publish]: unowned destination already exists: dist/typed-rest.zip
  at dist/typed-rest.zip
  fix: Move or delete the file that wphx does not own at this path, then rerun; nothing was published.
  fix: If an earlier build made it, the record of that build, build/wordpress/_GeneratedFiles.json, was deleted. Then delete everything that it built in `build/wordpress/` and `dist/`.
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
plugin and captures the request that `wp_update_plugins()` would send to
WordPress.org: the plugin is listed with `UpdateURI` `false`, and the bundled
Hello Dolly, a directory plugin without the header, with an empty one. The
test makes no network request, so the WordPress.org side of the rule rests on
WordPress's published documentation. The test then calls the plugin's REST
routes over HTTP, and deactivates and deletes it as the Plugins screen does;
after that the plugin's files and routes are gone.
`scripts/scaffold/test-plugin-blocks.py` and `test-plugin-markup.py` check that
the ZIP holds exactly the published plugin folder for a plugin with a block
(`block.json`, `editor/editor.js`, `editor/editor.asset.php`), for one with two
blocks, for one with hooks, REST
routes, a block, and a settings page, and for one with a markup package. CI
installs only the REST plugin's ZIP in WordPress; the block and markup lanes
install the plugin folder, whose files the ZIP matches byte for byte.

The ZIP has no SBOM, checksum file or signed provenance.

### Preparing a plugin for WordPress.org

Write [the plugin readme](https://developer.wordpress.org/plugins/wordpress-org/how-your-readme-txt-works/)
in `assets/readme.txt`. Use the exact lowercase filename. The file must
contain UTF-8 text, with no NUL bytes, and cannot be empty.
If you changed `paths.assetRoots` in `wordpress-hx.json`, place the file
directly inside one of those folders. Two matching files make the build
stop. A readme in a subfolder stays out.

For a directory submission, set `updateUri` to the plugin's own WordPress.org
page. For example, a project with the slug `typed-news` would use

```haxe
WordPress.plugin({updateUri: "https://wordpress.org/plugins/typed-news/"});
```

Run `wphx build`. The plugin folder and `dist/typed-news.zip` both contain
`typed-news/readme.txt` with the original bytes. Removing the source removes
the copy on the next build. Check the finished ZIP with Plugin Check before
submission. wphx leaves readme header validation and submission to you.

For a private plugin, keep the default `Update URI: false` to protect it from
[updates for another plugin with the same slug](https://make.wordpress.org/core/2021/06/29/introducing-update-uri-plugin-header-in-wordpress-5-8/).
Adding a readme leaves that default alone.

### What WordPress.org's Plugin Check says

WordPress.org checks each new plugin with its
[Plugin Check](https://wordpress.org/plugins/plugin-check/) plugin. The
generated PHP follows the rules that it checks:

- Every file that would run code when a visitor requests its URL ends at once
  where WordPress is not loaded (`if ( ! defined( 'ABSPATH' ) )`).
- No file leaves a global variable. WordPress loads a plugin's files among its
  own global variables, so a variable there could replace one of another
  plugin. `includes/runtime.php` and `uninstall.php` do their work in a
  function.
- The header names a `Domain Path` only for a folder that exists. wphx puts no
  translation files into a plugin, so it writes none.
- Plugin Check treats exception arguments in Haxe’s `php.Boot` as HTML output.
  To preserve the values that callers catch, wphx adds a `phpcs:ignore`
  comment for that rule on the affected `throw` statements in `php.Boot` only.

The current WordPress test runs Plugin Check 2.2.0 on two installed builds of
Recipe Cards. The private example must report exactly two errors, one for
`Update URI: false` and one for the missing readme. A temporary copy with the
directory URL and a readme must have zero errors. Warnings are allowed.
This check cannot predict whether the directory will accept a submission.

### Updates and the Update URI header

The main file's header ends with `Update URI: false`, unless the declaration
names the plugin's own update server:

```haxe
WordPress.plugin({updateUri: "https://updates.example.com/typed-news/"});
```

WordPress regularly sends the list of installed plugins to the WordPress.org
update check, which matches each plugin by its slug. Without an `Update URI`,
a directory plugin with the same slug would be offered as an update, and
installing it would replace the Haxe-built plugin with different code. Since
WordPress 5.8, WordPress.org returns no update for a plugin whose
`Update URI` is set to anything other than its own page,
`https://wordpress.org/plugins/<slug>/`. WordPress 7.0 still lists the plugin
in that request, with its `UpdateURI` field; WordPress.org applies the rule.

`updateUri` must be an `https://` URI with a host. Any other value is a
compile error at the option. For a host other than WordPress.org, WordPress
asks the `update_plugins_<host>` filter for update data, so a self-hosted
plugin must answer that filter; WordPressHx does not generate an updater. A
plugin published in the WordPress.org directory would set
`https://wordpress.org/plugins/<slug>/`.

## The Haxe line of an error in the browser

The browser runs one minified script, so an error in the editor names a place
such as `editor.js?ver=1c0643854b431aa80cf1:1:3689`. Copy the complete error from
the browser's console into a file, and run this in the project:

```console
wphx trace error.txt
```

It prints the error as it is, and under each line that is in a script of the
plugin the place that it comes from:

```text
TypeError: Cannot read properties of undefined (reading 'label')
    at edit (http://localhost:8080/wp-content/plugins/shop-charts/editor/editor.js?ver=1c0643854b431aa80cf1:1:3689)
    => src/shop/charts/editor/ChartViews.hx:8:38

First place in your code: src/shop/charts/editor/ChartViews.hx:8:38
```

- `wphx trace -` reads the error from standard input. The command needs no
  network, and changes no file. It reads stacks as Chrome and Node write them,
  and the form `name@address:line:column` of Firefox and Safari. The tests have
  no error from a real Firefox or Safari.
- A place can also be in a TypeScript file of the project, in an npm package
  (`chart-kit/Sparkline.js:9:76 (npm package)`), or in WordPressHx, Genes or
  Haxe itself. `First place in your code` names the first place in your own code;
  notes can follow it.
- Lines of WordPress and of other plugins stay without a place. A few places in
  your scripts have no known source line, such as code that the bundler made;
  the command says so.

The places come from the source maps that every `wphx build`, and every save in
`wphx dev`, writes to `dist/<slug>-source-maps/`. They are not in the plugin or
its ZIP, and nothing in the script points to them, so a visitor cannot read
them. They hold the paths and line numbers of your Haxe files and the names of
your variables, but not the source text, and no path of your computer.

The version in a script's address (`?ver=`) is made from the script's bytes. So
`wphx trace` knows when the site runs another build than the last one here:

- Another version: the command shows no place for that script, because it would
  be a wrong one, and ends with `WPHX1301` (exit code 3). For a plugin that you
  released, keep the folder with the maps of each release beside its ZIP, and
  run `wphx trace error.txt --maps <that folder>`. This also works outside a
  project. The lines are those of the source of that release.
- No version, for example because a cache plugin removes it: the command shows
  the places and says that it could not compare. A plugin that joins scripts
  into one file changes the places, and the command cannot read them.
- A Haxe file that changed since the build: the command says so, as the line can
  be another one now. With `--maps` it does not compare.

Without maps, before the first build, it ends with `WPHX1300`; `WPHX1302` is an
empty or missing file, and `WPHX1303` a map that wphx did not write.

**In `wphx dev` you need no command.** The site's copy of the plugin tells the
browser's developer tools where the map is, and there the map has the text of
your Haxe and TypeScript files. So the console shows `ChartViews.hx:8:10` where it
showed `editor.js:1:3590`. Code of npm packages and of WordPressHx is marked as
code that is not yours. `build/` and the ZIP have no part of this. We looked at
the console in Chromium; the tests check the script and the map that the site
serves, not a browser's tools.

The maps are ordinary Source Map v3 files.

### The Haxe line of an error in PHP

The same command reads a PHP error, such as one that WordPress writes to
`wp-content/debug.log` with `WP_DEBUG_LOG` on. Copy the error with the lines of
its stack trace into a file:

```console
wphx trace error.txt
```

```text
PHP Fatal error:  Uncaught DivisionByZeroError: Modulo by zero in .../trace/me/Labels.php:38
=> src/trace/me/Labels.hx:21
Stack trace:
#0 .../trace/me/Labels.php(52): ...\trace\me\Labels::share(5, 0)
=> src/trace/me/Labels.hx:12
#1 .../wp-content/plugins/trace-me/includes/PrivateBridge.php(19): ...\trace\me\Labels::title('Alone', 5)
=> PHP that wphx adds
#2 .../wp-includes/class-wp-hook.php(369): Trace\Me\PrivateBridge::title('Alone', 5)

First place in your code: src/trace/me/Labels.hx:21
PHP names no version of a file, so wphx cannot tell whether the site runs the last build.
```

(The paths are shortened here.) It covers the PHP that comes from your Haxe:
the callbacks of a plugin and what they call, and the markup package of a
plugin or a theme.

- For `throw "text"`, PHP names Haxe's own `Exception.php` first. The first line
  of the stack trace, and `First place in your code`, name your `throw`.
- PHP writes no column, and no version of the file. So the command shows only
  the line, and cannot tell whether the site runs the last build; it says so.
  For a released plugin, pass the maps of that release with `--maps`.
- One line of PHP can come from several lines of Haxe. The place is then the first
  of them: for an error in the third line of an object literal or of a `return`
  with HXX, the line where the literal or the `return` starts.
- A few lines of PHP are Haxe's own, such as the one that starts a class. The
  command then names the class: `the Haxe class trace.me.Start, which has no known
  line for this place`.
- Where Haxe puts the body of a small function of WordPressHx in place of the
  call, the place is the statement of your code around the call. Without one, the
  command names the line in WordPressHx and your class.
- PHP that you wrote by hand has no place: PHP already names your own file.
- It also reads WordPress's email about a fatal error, in English, and a complete
  `debug.log`. The summary then names the first error in the file, which is the
  oldest one.
- On a site where the plugin's folder has another name, your markup package has no
  places. Your other Haxe has them. When no line of the error has a place, the
  command says what to change in the error.

`packages/cli/scripts/test-php-trace.py` lets PHP make such errors in a built
plugin and in a theme, and compares each place with the text of the source file.
It also checks that the plugin has the same bytes as one that stock Haxe wrote
without source maps.

`packages/cli/scripts/test-warm-editor.py` requires the same maps from
`wphx dev` as from `wphx build`. `scripts/scaffold/test-npm-packages.py` makes
real errors in the minified script of a plugin, in its Haxe, its TypeScript and
an npm package, and compares each place with the text of the source file.

The next two commands are older ones, for a stack and a source index that this
repository's own fixtures write; `wphx build` writes no such index. A checkout
also has them as `wphx-sdk trace`; the npm package does not.

## PHP trace command

Capture the native PHP exception as normal, then correlate it against the exact
source index from the same build:

```bash
wphx trace php failure.stack \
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
wphx trace browser browser.stack \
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
replayed it with Genes 1.38.0, and it now runs with the repository's one Genes
pin in development, minified production, and two-stage modes. G2.4 separately projects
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
