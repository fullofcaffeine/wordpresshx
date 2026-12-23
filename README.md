# WordPressHx

**Write a WordPress plugin in one typed language, and ship the plain PHP, JavaScript and `block.json` that WordPress already runs.**

The language is [Haxe](https://haxe.org), with HXX, its inline HTML-like markup. The `wphx` command compiles a plugin written in them into the files WordPress runs like any other plugin, and the generated PHP writes the HTML. WordPressHx does not replace, fork or patch WordPress.

> **Status: pre-release, milestone M1.** One plugin written only in Haxe and HXX, [Recipe Cards](examples/first-vertical/README.md), is runtime-tested in WordPress 7.0, the only WordPress version tested. Nothing is released: no package is published, and nothing is production-supported.

**Who it is for.** WordPress developers who maintain PHP together with JavaScript or TypeScript and want mistakes in the wiring between them (hook names, callback arguments, REST permissions, escaping, block attributes) found by a compiler, not by a visitor. You do not need to know Haxe to read the examples. Today it is for trying out, not for a site that must ship.

**Why choose it:**

- **Wiring mistakes are compile errors.** A hook is a typed reference, so its name is written once, where it is declared: in `CoreHooks`, which has typed contracts for 1,494 WordPress 7.0 core hooks, or in the plugin's own declaration of any other hook. A callback that does not take what the hook's contract says, and a route handler that reads a parameter the path does not have, both fail at the line that causes them, before WordPress runs. The compiler checks your code against the contract, not the contract against WordPress: most core contracts come from WordPress's docblocks, and where a call passes another type at run time, the callback is skipped and the call is reported.
- **A REST route cannot ship without a permission decision.** WordPress only warns about a missing `permission_callback`; here the route does not compile until it says `Public` or names a capability, such as `UserCan(EditPosts)`.
- **Output is escaped by where a value appears.** In server HXX the compiler picks `esc_html`, `esc_attr` or `esc_url` from the value's position. A plain string in a URL attribute does not compile: a URL is a literal, or a link to one of the plugin's own admin screens (`SettingsPage.url(SyncSettings)`), which WordPress's `admin_url()` makes and the generated PHP checks before it writes it.
- **A block is declared once, with the rest of the plugin.** A block is one entry in `WordPress.plugin`, beside the hooks and routes. One Haxe class gives the block its name and its attributes for `block.json`, for the editor view and for the PHP render function, which takes the attributes as one value of that class; a render function that disagrees with it does not compile.
- **The result is a normal plugin.** `wphx build` writes a ZIP that installs with WordPress's plugin upload installer. The server needs no Haxe or Node, and other plugins can inspect and unhook the generated callbacks. The plugin leaves PHP's error reporting and error handler to WordPress, so a warning from another plugin stays a warning ([`packages/cli/README.md`](packages/cli/README.md#php-error-handling)). A plugin with Haxe callbacks needs PHP's mbstring extension and UTF-8 as the site encoding, which WordPress installs by default; on another site it does not start, and it says why at activation and on admin screens ([site requirements](packages/cli/README.md#site-requirements-mbstring-and-utf-8)).

The checks behind these five: `packages/cli/scripts/test-project-api.py` (hook and route compile errors), `scripts/wordpress-hooks/test.sh` and `scripts/scaffold/test-plugin-rest.py` (a call with another type skipped and reported in WordPress), `packages/hxx/scripts/test-server.sh` (escaping), `scripts/scaffold/test-plugin-dynamic-block.py` (the block), `scripts/scaffold/test-plugin-private-wordpress.sh` (inspecting and unhooking), `scripts/scaffold/error_probe.py`, which `scripts/scaffold/test-plugin-production.py` and `scripts/scaffold/test-plugin-settings.py` run (PHP error handling and the mbstring and UTF-8 requirement), and `scripts/examples/test-first-vertical.sh` (the ZIP installed and used in WordPress 7.0). The capabilities are few so far; see [Not yet](#not-yet).

**[Why WordPressHx](docs/why-wordpresshx.md)** makes the full case: the problems of WordPress development in PHP plus JavaScript, a before and after for each, why Haxe, how it compares with PHPStan and TypeScript, what it costs today, and where it is going.

**What the status rests on.** `bash scripts/examples/test-first-vertical.sh` builds Recipe Cards with `wphx build`, installs its ZIP in WordPress 7.0 with `Plugin_Upgrader` (the installer behind Plugins > Add New Plugin > Upload Plugin), and checks its action, filter, six REST routes, two server-rendered blocks (one lists posts through a loader) and settings page over HTTP and in the block editor, its text in German from a translation installed where language packs go, and that deleting it removes its files and settings. CI runs this check on every pull request that changes code. Recipe Cards is checked on WordPress 7.0 with PHP 8.4 and MariaDB 11.4 (the official `wordpress:7.0.0-php8.4-apache` image). The same ZIP is also installed, used over HTTP and deleted in WordPress 7.0 on PHP 7.4.33, the lowest PHP its header accepts, where PHP must log no error, warning, notice or deprecation; the block editor and the German text are checked on PHP 8.4 only. Narrower checks also use MySQL 8.4.

**What M1 does today.** These things, each checked in real WordPress 7.0 or by the compiler on every code change. Details and limits: [What works today](#what-works-today); what is missing: [Not yet](#not-yet).

- **A complete example plugin**, [Recipe Cards](examples/first-vertical/README.md), written only in Haxe and HXX: a filter and an action, six REST routes (three read posts), two server-rendered blocks (one lists posts through a loader), a settings page, translatable text, and cleanup when it is deleted. Installed from its ZIP in WordPress 7.0, used over HTTP and in the block editor, and checked, on a German site, for its server-rendered text and its recipe card's edit view in German: `scripts/examples/test-first-vertical.sh`.
- **Typed hooks**: 1,494 WordPress 7.0 core hook contracts in `CoreHooks` (five reviewed by hand, the rest generated from core's docblocks), and declared contracts for any other hook. A callback that does not fit is a compile error: `packages/cli/scripts/test-project-api.py`; in WordPress: `scripts/wordpress-hooks/test.sh`, `scripts/scaffold/test-plugin-private-wordpress.sh`.
- **REST routes**, one line each: `GET` reads, and `POST`, `PUT`, `PATCH` and `DELETE` writes whose handler takes a typed JSON body. A handler of any method may take typed query values, which the route registers as WordPress `args` (types, required values, defaults, fixed sets of values). Each has a required permission and typed answers (records, lists, fixed sets of values, a 404 for a missing record), and a logged-in browser's write without the REST nonce runs as a visitor's, so a `UserCan` route answers 401: `packages/cli/scripts/test-project-api.py`, `scripts/scaffold/test-plugin-rest.py`.
- **A settings page from one class**, through the WordPress Settings API, whose values hooks, routes, render functions and the page's intro (HXX shown above the form) read: `scripts/scaffold/test-plugin-settings.py`.
- **Admin notices** from a function that returns text, which is escaped, or server HXX, shown with WordPress's `wp_admin_notice()` only to the users and on the screens the declaration names, and only while the function returns a message: `packages/cli/scripts/test-project-api.py`, `scripts/scaffold/test-plugin-settings.py`.
- **Admin pages with typed forms** below Tools: a body of server HXX, such as a table of records, and forms that run Haxe functions after generated checks of the nonce, the capability, every submitted value and the post that the form names: `packages/cli/scripts/test-admin-pages.py`, `scripts/scaffold/test-plugin-admin-page.py`.
- **Links to the plugin's own admin screens** in server HXX: `SettingsPage.url`, `PostTypes.listUrl` and `PostTypes.newUrl` write WordPress's `admin_url()` with the planned page slug or post type name, also on a site served from a subdirectory, and an `admin_url` filter result that is not such a link, or that `esc_url` or the browser would turn into a `//host` link, gives an empty one: `packages/cli/scripts/test-project-api.py`, `scripts/scaffold/test-plugin-settings.py`, `scripts/scaffold/test-plugin-content.py`.
- **A custom post type from one class**, whose fields are its typed post meta, in the REST API, with generated sanitize and auth callbacks for every meta value, and **taxonomies** from empty classes, attached to post types named by class, never by string. `Editor.metaPanel(Task, {title})` edits the meta in the block editor (below); the REST API writes it too: `scripts/scaffold/test-plugin-content.py`.
- **Activation, deactivation and uninstall**, with the plugin's settings deleted when it is deleted: `scripts/lifecycle/test-wordpress.sh`.
- **Blocks and editor extensions** in the same declaration: static and dynamic blocks, several per plugin, an editor sidebar, a typed data store and code that runs when the editor loads: `scripts/scaffold/test-plugin-blocks.py`, `scripts/examples/test-editor-examples.sh`.
- **Server HXX escaped by where each value appears**, and **loaders**, functions that read WordPress and hand a block's markup typed data: `packages/hxx/scripts/test-server-wordpress.sh`, `scripts/scaffold/test-plugin-markup.py`, `scripts/examples/test-first-vertical.sh`.
- **Plugin text in the site's language** (`tr`, `trn`), on the server and in the block editor: found by `wp i18n make-pot` in the PHP and in the built editor scripts, compiled by WP-CLI (`make-mo`, `make-json`), and shown in German on a German site in the public pages, the settings page, a block's edit view and a sidebar, with a translation's HTML shown as text: `scripts/examples/test-first-vertical.sh`, `scripts/examples/test-editor-examples.sh`. Every `block.json` names the plugin slug as its text domain, also for a block in another namespace, and a static block's save view may not translate: `scripts/examples/test-first-vertical.sh`, `scripts/scaffold/test-plugin-blocks.py`.
- **Reading posts (and a page by id) and the site's name** from plugin code (`wordpresshx.api`): `packages/cli/scripts/test-wordpress-api.py`, `scripts/examples/test-first-vertical.sh`.
- **Typed writes of posts** (`Posts.create`, `update`, `trash`, `deletePermanently`): title, content, slug, status, the terms of the plugin's own taxonomies and the post meta of its own post types. WordPress is asked for every right before anything is written: `packages/cli/scripts/test-wordpress-api.py`, `packages/cli/scripts/test-project-api.py`, `scripts/scaffold/test-plugin-content.py`.
- **Typed reads of the plugin's own post types, post meta and terms** (`Posts.find`, `Posts.list`, `Terms.forPost`): `packages/cli/scripts/test-wordpress-api.py`, `packages/cli/scripts/test-project-api.py`, `scripts/scaffold/test-plugin-queries.py`.
- **A classic theme from one declaration** (`WordPress.theme`), started with `wphx new theme` ([Write a classic theme](#write-a-classic-theme)): a template for each of seven slots of the hierarchy (`Index`, `Single`, `Page`, `Archive`, `FrontPage`, `Search`, `NotFound`), a header and a footer in server HXX, its metadata and an optional hand-written stylesheet, built into `style.css`, `functions.php`, `header.php`, `footer.php`, `comments.php` and one PHP template per slot, which WordPress's own template hierarchy picks. Lists show their pagination, posts their `post_class()`, featured image, page links and comments, and the header and footer the site's custom logo and typed menu locations; `supports` turns on `custom-logo`, `post-thumbnails`, `wp-block-styles` and `responsive-embeds`. Template text written with `tr`, the generated texts such as the skip link and the comment count, and the theme's name are translated from the theme's file in `wp-content/languages/themes/`, which WordPress loads by itself (checked in Slovenian; `trn` in a theme is checked only as compiled PHP). A slot can keep a hand-written PHP template (`Templates.external`), copied as it is and checked only with `php -l`. A pinned Theme Check run reports three REQUIRED items and one WARNING. For the WordPress.org directory a theme needs a `readme.txt` with a copyright notice, a `screenshot.png`, and no `Update URI` header. wphx cannot add or remove these yet, so the ZIP must be edited by hand (`wordpresshx-sdk-083.9`). Installed from its ZIP in WordPress 7.0, it renders the same HTML as the same theme written by hand on every request checked: the front page with the latest posts and with a static page, posts, a page, searches, a category and an author archive, a 404 and the page of posts, and again with its `single.php` kept in hand-written PHP; a theme from `wphx new theme` installs and renders its templates: `scripts/scaffold/test-theme.py`.
- **An installable plugin ZIP**, and the same bytes from two builds of the same source: `scripts/scaffold/test-plugin-rest.py` (installed with WordPress's upload installer), `scripts/scaffold/test-plugin-production.py` (two projects, identical output on one machine). Recipe Cards also builds to the same bytes on Linux and macOS (x86_64) (`scripts/examples/test-cross-platform-build.py`), and on Linux with Node 22, 24 and 26 (`scripts/examples/test-node-range.py`); Windows builds are not compared.
- **The `wphx` command** for a plugin project: `new`, `build`, `check`, `test` and `dev`, a local WordPress 7.0 site that rebuilds the plugin on save. The rebuild and the page reload are tested in that site for a plugin without blocks or markup. For Recipe Cards, which has both, saves are tested without the site: after each one, what `wphx dev` publishes must equal a cold `wphx build` (`packages/cli/scripts/test-warm-editor.py --dev`). After a passing build, a save that changes only the text of `//` comments compiles nothing, in plugins with blocks and markup too. Such a save is still compiled when a changed file holds inline markup (a block view or a markup function), type parameters or `#if`, or when the project has a macro (`packages/cli/scripts/test-dev-comment-saves.py`, and `test-warm-editor.py --dev` on Recipe Cards). The quick start takes about 2 minutes on a machine with the prerequisites installed (97 s in CI), plus the first Docker image download; CI fails it above 300 s: `scripts/examples/test-quick-start.sh`, `scripts/scaffold/test-plugin-production.py`.

Canonical source: [github.com/fullofcaffeine/wordpresshx](https://github.com/fullofcaffeine/wordpresshx).

## Why write a plugin in Haxe

**Is it less code? Somewhat, in the one plugin measured so far.** We compared Recipe Cards with a twin in PHP and JavaScript that passes the same WordPress checks (run by hand, not in CI). The twin was written from the example's README and its WordPress checks, before its author opened the Haxe source; five parts were later changed by the author of a Haxe change, so they are not independent: the answers of its three post routes (when routes could return posts), its settings reads (`wordpresshx-khj.1.6`; ids in backticks like this one are entries in the project's issue tracker), the `"className": false` its blocks no longer set once wphx applied the block wrapper attributes (`wordpresshx-khj.1.73`), its vegetarian switch, a `ToggleControl` in place of a button (`wordpresshx-sdk-plan.7.7`), and the `aria-live` attributes in its edit views (`wordpresshx-sdk-095`). The Haxe code needs 0.70 to 0.75 times the twin's code tokens, depending on whether the twin's PHP is in seven files or one, and 0.75 to 0.80 with the project configuration files; both sides translate their display text. Since each lane has one `import.hx` that holds the imports of all its modules (`wordpresshx-khj.1.72`), Haxe's import lines cost 100 tokens against the twin's 116 (67 with its PHP in one file); before, they cost 317, and the code ratio was 0.80 to 0.86. The gain is all import lines: without imports on either side the ratio is 0.69 to 0.73, as before. These ratios count the two `import.hx` files as code shared by the whole plugin. The block that lists posts through a loader (`wordpresshx-khj.1.24`) costs Haxe 1.02 times the twin's tokens, or 1.12 with an even share of those shared imports (1.36 before `import.hx`). Before REST answers could be lists and records the code ratio was 0.84 to 0.91 (0.91 to 0.98 with configuration), and before routes became one line each, 0.89 to 0.97 (0.95 to 1.04). It needs less for the settings page and its cleanup on uninstall (0.39 to 0.40, or 0.41 to 0.43 with its share of the shared imports, since settings became a class whose fields are the options and are deleted with the plugin by default), the REST routes (0.63 to 0.70), the three routes that read posts through the typed WordPress API (0.42 to 0.47) and the recipe card block (0.83 to 0.86, or 0.89 to 0.92 with an even share of the shared imports), and more for the action and filter. The built plugin is bigger than the twin and loads more PHP on every request, though both make the same database queries ([measured costs](benchmarks/costs.md), for this one plugin). One small plugin and one twin are not a general result. The [density benchmark](benchmarks/README.md) has the numbers, the method, and how much the counting rule changes them; the epic `wordpresshx-khj.1` tracks the work on density. The compile-time checks below are the advantage that does not depend on the example.

WordPress connects a plugin's PHP by strings and arrays, so many mistakes in a hand-written plugin raise no error. They show up later in a browser, or never. Here is one part of Recipe Cards written both ways. [Why WordPressHx](docs/why-wordpresshx.md) has a before and after for each problem, with the exact compile errors.

**Before: hand-written PHP.** PHP and WordPress accept each commented line without an error:

```php
add_filter( 'the_tilte', 'recipe_cards_label' );   // misspelt hook: the filter never runs

add_action( 'rest_api_init', function () {
	register_rest_route( 'recipe-cards/v1', '/convert/(?P<grams>\d+)', array(
		'methods'  => 'GET',
		'callback' => 'recipe_cards_convert',
		// no permission_callback: WordPress registers the route as public
		// and logs a notice only when WP_DEBUG is on
	) );
} );

function recipe_cards_convert( WP_REST_Request $request ) {
	$grams = (int) $request['gram'];             // misspelt parameter: always 0
	return array( 'grams' => $grams, 'ounces' => (int) round( $grams / 28.349523125 ) );
}
```

The plugin header, `block.json` and the settings registration are more code to write by hand and keep in step with this code.

**After: Haxe**, from Recipe Cards' [`Site.hx`](examples/first-vertical/src/recipe/cards/Site.hx) and [`Kitchen.hx`](examples/first-vertical/src/recipe/cards/Kitchen.hx):

```haxe
WordPress.plugin({
	hooks: [Hook.filter(Hooks.theTitle, Kitchen.labelRecipe)],
	routes: [Rest.get("/convert/{grams}", Public, Kitchen.convert)]
});

public static function convert(grams:Int):Conversion {
	return {grams: grams, ounces: Math.round(grams / GRAMS_PER_OUNCE)};
}
```

Here the same mistakes are compile errors at the line that causes them, before anything runs:

- A hook is a typed reference such as `Hooks.theTitle`. A hook named by a string does not compile.
- A route without a permission does not compile: "must declare a permission: WordPress requires a permission_callback for every route". (WordPress itself only warns.)
- Each `{value}` of the path must name a handler parameter, and each handler parameter must be in the path, so `{gram}` against `convert(grams:Int)` does not compile. Neither does a parameter type that a path cannot carry. The parameter's type gives the pattern that WordPress matches (`\d+` for an `Int`), so there is no regular expression to write, and the namespace (`recipe-cards/v1`) comes from the plugin slug.
- A hook callback must take what WordPress passes. A `the_title` filter whose second parameter is a `String` fails with "`the_title` passes postId:Int at position 2".
- A dynamic block declares its attributes once, in a Haxe class. The editor view, `block.json` and the server render function all use that class, and a render function that does not take it, or that is not escaping server HXX, does not compile.

`packages/cli/scripts/test-project-api.py` compiles each hook, route and block mistake above and checks the error text and line. `scripts/scaffold/test-plugin-dynamic-block.py` does the same for the block through `wphx build`. CI runs both through `scripts/scaffold/test-production.sh`.

From the one declaration, `wphx build` writes the rest:

- the plugin header;
- the `add_filter` and `add_action` calls;
- `register_rest_route` with the route pattern and a `permission_callback` (`__return_true` for `Public`, a `current_user_can` check for `UserCan`);
- the block's `block.json`, editor script and render callback;
- adapters that check each argument's PHP type before they call your Haxe code. For example, a `grams` value above Haxe's 32-bit `Int` range gets a 400 from WordPress and never reaches `convert`.

The generated adapters and markup classes are readable PHP that uses ordinary WordPress APIs, so other plugins can inspect and remove their callbacks. (The bodies of your own callbacks are compiled by Haxe's PHP target into `private/wordpresshx/`; no readability claim is made for that output.) `scripts/examples/test-first-vertical.sh` checks three things: that the Recipe Cards ZIP holds exactly the files its build test lists by hand, that `block.json` matches the Haxe declaration, and that WordPress 7.0 runs the plugin as declared.

## Quick start

This builds the `wphx` command from a clone, builds the example plugin [Recipe Cards](examples/first-vertical/README.md), and runs it in a local WordPress 7.0 site. You need Linux or macOS (CI runs these steps on Ubuntu 24.04; on macOS 15 it builds `wphx` and Recipe Cards, but does not run `npm test` or `wphx dev`) with:

- Node 22.17 or later in the 22 line, 24.11 or later in the 24 line, or 26.1 or later in the 26 line (`^22.17.0 || ^24.11.0 || ^26.1.0`), with the npm it comes with. CI runs every job on 22.17.0 and these steps on 24.24.0 and 26.1.0 too, and checks that Recipe Cards builds to the same bytes on each. On another version, `wphx doctor` and `wphx build` print a warning and go on ([Node and npm versions](packages/cli/README.md#node-and-npm-versions)).
- Lix and Haxe 4.3.7: `npm install --global lix@15.12.4`, then `lix install haxe 4.3.7 --global`. You do not need to install Neko: the build downloads it through Lix.
- PHP 8 on the command line, Python 3, curl and Git.
- Docker with Compose v2, for `wphx dev`.

How long it takes, from `git clone` to the `wphx dev` ready line, measured on 2026-12-09 on a 12-core Apple silicon Mac that other jobs kept busy (load averages from 14 to 57):

- about 100 s when the machine has built `wphx` before, so npm's cache and the Lix library store are warm, in a fresh clone with nothing installed;
- about 2 minutes (113 s) the first time, with an empty npm cache and no Haxe libraries;
- plus, on the first `wphx dev` on a machine, the download of the WordPress and MariaDB images (about 370 MB compressed), which these times do not include.

CI runs the same commands from a fresh checkout and fails if they take more than 300 s (see below); on its runners, which start with nothing cached and pull the images, they took 97 s when the check was added. The first run downloads:

- Neko 2.4.0, through Lix: Haxe's `haxelib` needs it, and `lix install haxe` does not download it;
- the Haxe libraries that `packages/cli`, `packages/gutenberg` and `packages/hxx` pin, through Lix, and reflaxe 4.0.0-beta through haxelib;
- the part of the Gutenberg build tooling that a plugin build needs (the `dependencies` of `packages/gutenberg/build-tooling`, installed with `npm ci --omit=dev`): 1,506 npm packages, about 560 MB in `packages/gutenberg/build-tooling/node_modules`, nearly all of them pulled in by `@wordpress/scripts`. On the same Mac on 2026-12-10, `npm ci` installed them in about 16 s with a warm npm cache and 19 s with an empty one, while the first command compiles `wphx`; that whole command took 26 to 28 s with warm caches. The repository's own checks install the tooling's devDependencies too: 1,734 packages, about 1 GB;
- Composer 2.10.2 and the 10 Composer packages of the PHP quality tools, about 60 MB in `tooling/php-quality`;
- on the first `wphx dev`, the two Docker images.

```bash
git clone https://github.com/fullofcaffeine/wordpresshx.git
cd wordpresshx
npm --prefix packages/cli run build   # installs the pinned tools, writes packages/cli/build/wphx.js
(cd packages/cli && npm link)         # puts wphx on your PATH
cd examples/first-vertical
wphx build                            # writes the plugin ZIP, dist/recipe-cards.zip
npm test                              # runs the plugin's Haxe tests with wphx test
wphx dev                              # starts WordPress 7.0 with the plugin active
```

`npm test` runs `wphx test`, which runs the plugin's tests in `test/` on the Haxe interpreter; one of them checks that `Kitchen.convert(250)` gives 9 ounces. It prints one line per test and exits with status 5 if a test fails or does not compile. It needs no WordPress and no PHP.

`wphx dev` first builds the plugin again. Its PHP is the PHP `wphx build` just checked, so it prints `✓ format-and-static-check: reused the last passing PHP quality result (same generated PHP, policy, tools, PHP and wphx)` instead of running the PHP tools a second time ([Project commands](packages/cli/README.md#project-commands) explains when wphx reuses that result). It then prints `✓ wordpress ready at http://127.0.0.1:8888/` (or the next free port) and, under it, the address of `wp-admin`, the user `wordpresshx_admin` and a password for this site. Open `/?rest_route=/recipe-cards/v1/convert/250` at that address: the plugin's REST route, written in Haxe, answers `{"grams":250,"ounces":9}`. Log in to try the Recipe card block in the editor and the page under Settings > Recipe cards; the check below loads that page as the administrator, but does not use the block under `wphx dev` yet. Press Ctrl-C to stop `wphx dev`. It stops the site and keeps it: the next `wphx dev` in this directory prints the same password and has the posts, uploads and settings you made. `wphx dev --fresh` deletes the site and installs a new one with a new password ([The development WordPress site](packages/cli/README.md#the-development-wordpress-site) has the details, including how to delete a site).

Do not run `npm install` in a project: the `@wordpress-hx/cli` dependency it names is not published, and the linked `wphx` stands in for it. [`packages/cli/README.md`](packages/cli/README.md#build-wphx-from-this-checkout) explains the build command, and [Project commands](packages/cli/README.md#project-commands) explains `wphx test`.

`bash scripts/examples/test-quick-start.sh` runs these commands without a terminal, in the `haxe (cli)` CI job: it builds and links `wphx`, builds Recipe Cards, runs `npm test` there and in a new plugin from `wphx new plugin`, adds a test that throws to that plugin and expects `wphx test` to fail with status 5, waits for `wphx dev` to print the ready line and the login, checks that its build reused the result of `wphx build`, checks the route's answer, logs in to `wp-admin` over HTTP with the printed password, loads Settings > Recipe cards as that administrator, stops `wphx dev` with Ctrl-C (SIGINT), and checks that the site's Docker containers and networks are gone and its volumes kept. It prints how long each README command took (for `wphx dev`, until the ready line) and fails when they add up to more than 300 s; the clone and its own extra checks are not counted. After it, the same CI job runs `packages/cli/scripts/test-wphx-test.py` for the other results of `wphx test` and `packages/cli/scripts/test-php-quality-reuse.py` for when a build reuses the PHP quality result. `scripts/scaffold/test-plugin-production.py` checks, on a new plugin, that a restart keeps a post, an upload and the password, and that `wphx dev --fresh` removes them.

## Write a classic theme

In a hand-written theme, a misspelt template file, a missing escape or a menu that nothing shows fails silently. Here a misspelt template slot and a menu location that no record reads are compile errors, and server HXX escapes text for where it appears, so there is no escape to forget.

A project builds one plugin or one classic WordPress theme: a theme of PHP templates that WordPress's own template hierarchy picks. `wphx new theme` starts a theme as `wphx new plugin` starts a plugin. With `wphx` on your PATH, as the [quick start](#quick-start) leaves it:

```bash
wphx new theme quiet-notes   # writes a new theme project in quiet-notes/
cd quiet-notes
wphx build                   # writes the theme and its ZIP, dist/quiet-notes.zip
npm test                     # runs the theme's Haxe tests with wphx test
```

Upload `dist/quiet-notes.zip` in Appearance > Themes > Add New Theme > Upload Theme, and activate it. The ZIP holds an ordinary classic theme: `style.css`, `functions.php`, `header.php`, `footer.php`, `comments.php`, `index.php`, `single.php`, `page.php` and the PHP classes of its markup. The server needs no Haxe or Node. `wphx dev` builds a theme, but does not activate it in its WordPress site yet.

**What you write.** `src/quiet/notes/Site.hx` declares the theme. Each function that it names is in the markup package, `src/quiet/notes/markup/`:

```haxe
WordPress.theme({
  stylesheet: "assets/theme.css", // hand-written CSS, which loads after style.css
  menus: [MenuLocations.of("primary", "Primary menu")],
  header: SiteHeader.render,
  footer: SiteFooter.render,
  templates: [
    Templates.of(Index, Listing.render),
    Templates.of(Single, Article.render),
    Templates.of(Page, PageView.render)
  ]
});
```

A template's function returns server HXX and takes a record whose fields name the WordPress values that it reads. wphx writes the PHP template, which reads exactly those values with WordPress's own template tags, inside WordPress's own Loop. [Classic themes](packages/cli/README.md#classic-themes-wordpresstheme) describes the other slots (`Archive`, `FrontPage`, `Search`, `NotFound`), the values that each record can read, theme supports, the custom logo and featured images.

**What the compiler checks.** Here are `single.php` and `index.php` of a small theme, written by hand and in Haxe:

```php
// Before: single.php, written by hand. Each escape is remembered, and each value read by name.
get_header(); ?>
<main id="content" class="site-main">
<?php while ( have_posts() ) : the_post(); ?>
<article <?php post_class( 'entry' ); ?>>
  <h1 class="entry__title"><?php echo esc_html( get_the_title() ); ?></h1>
  <p class="entry__date"><a href="<?php echo esc_url( get_permalink() ); ?>"><?php echo esc_html( get_the_date() ); ?></a></p>
  <div class="entry__content"><?php the_content(); ?></div>
  <?php wp_link_pages(); ?>
  <?php comments_template(); ?>
</article>
<?php endwhile; ?>
</main>
<?php get_footer();
```

```haxe
// After: the slot, the record and the markup; wphx writes single.php, which calls the same template tags,
// and comments.php, which comments_template() loads.
WordPress.theme({templates: [Templates.of(Index, Listing.render), Templates.of(Single, Article.render)]});

typedef Entry = {
  final title:String;
  final link:ValidatedUrl;
  final date:String;
  final content:PostContent;
  final postClass:String; // post_class()
  final pageLinks:TemplateTagHtml; // wp_link_pages()
  final comments:TemplateTagHtml; // comments_template()
}

public static function render(post:Entry):ServerMarkup {
  return <article class={"entry " + post.postClass}>
    <h1 class="entry__title">{post.title}</h1>
    <p class="entry__date"><a href={post.link}>{post.date}</a></p>
    <div class="entry__content">{post.content}</div>
    {post.pageLinks}
    {post.comments}
  </article>;
}
```

The `index.php` half shows what a record without `content` gives. In a hand-written listing, whether the `the_content` filters run for each post depends on which template tags the file calls; here the record states what the template reads, and a record without `content` never runs those filters (other plugins' filters and core's lazy-loading counters) for the listed posts.

```php
// Before: index.php, written by hand.
get_header(); ?>
<main id="content" class="site-main"><section class="posts">
<?php if ( have_posts() ) : while ( have_posts() ) : the_post(); ?>
<article class="post-summary">
  <h2><a href="<?php echo esc_url( get_permalink() ); ?>"><?php echo esc_html( get_the_title() ); ?></a></h2>
  <p>No. <?php echo esc_html( (string) get_the_ID() ); ?>, <?php echo esc_html( get_the_date() ); ?></p>
</article>
<?php endwhile; else : ?>
<p>Nothing here yet.</p>
<?php endif; ?>
<?php the_posts_pagination(); ?>
</section></main>
<?php get_footer();
```

```haxe
// After: no `content` field, so the generated index.php reads id, title, link and date only, and after the
// Loop the request's pagination, the second record.
typedef Summary = {final id:Int; final title:String; final link:ValidatedUrl; final date:String;}

public static function render(posts:Array<Summary>, request:{final pagination:TemplateTagHtml;}):ServerMarkup {
  return <section class="posts">
    <if {posts.length == 0}><p>Nothing here yet.</p><else>
      <for {post in posts}><article class="post-summary">
        <h2><a href={post.link}>{post.title}</a></h2>
        <p>No. {post.id}, {post.date}</p>
      </article></for>
    </if>
    {request.pagination}
  </section>;
}
```

In the hand-written files, WordPress raises no error for a mistaken file name, value or escape. In Haxe:

- **Slots, not file names.** A template names its place in the hierarchy with a `TemplateSlot` constructor. WordPress silently ignores a misspelt `singel.php`; `Templates.of(Singel, ...)` is a compile error whose fix is "Rename `Singel` to `Single`".
- **Typed fields.** A misspelt field (`titel`), a field of another type (`content:String`), a value that the slot does not give (`pageLinks` in a list), and a featured image without the `PostThumbnails` support are compile errors at the field, each with its fix (the [`WPHX80xx` errors](packages/cli/README.md#wphx8001)).
- **Checked links.** A post's `link` and the site's `homeUrl` are `ValidatedUrl` values. The generated PHP keeps a URL only when it passes the run-time rule of typed links, so a `post_link` filter that returns `javascript:alert(1)` or `//other.test/x` gives `href=""`. The hand-written `esc_url( get_permalink() )` keeps `//other.test/x`, a link to another host.
- **Escaping by position.** A title is written with `esc_html`. HTML that WordPress rendered, such as the content, the comments, a menu or the pagination, has its own types, `PostContent` and `TemplateTagHtml`, which only the generated PHP makes. Server HXX writes them as they are in element text, and refuses them in an attribute.
- **Menus that show.** A menu location that no record reads is a compile error, so each location that Appearance > Menus offers is shown somewhere.

**Keep a template in PHP.** While a theme moves to Haxe, a slot can keep a hand-written PHP file:

```haxe
templates: [
  Templates.of(Index, Listing.render),
  Templates.external(Single, "assets/templates/single.php")
]
```

**Not checked for escaping.** wphx copies the file as it is and checks only that it parses (`php -l`); what it prints is yours, as in any hand-written theme. The copy is the theme's `single.php`, which WordPress's hierarchy picks like any other template. The file reads WordPress values itself, with no typed record, and `php -l` runs with the `php` on your PATH, not against the theme's `Requires PHP: 7.4`. A hand-written template calls `get_header()` and `get_footer()` and writes `<main id="content">` itself, or the skip link goes nowhere. Start it with `<?php defined( 'ABSPATH' ) || exit; ?>`, the line that the generated templates have: without it, a request for the file's own URL ends in a PHP error. wphx does not add the line. In a file that starts with `declare` or `namespace`, write `defined( 'ABSPATH' ) || exit;` after those statements. The path names a `.php` file of UTF-8 text, not empty, in an asset root (`assets/` by default; `paths.assetRoots` in `wordpress-hx.json` lists them), from the project root and with the exact letter case of each name. A missing file (`WPHX8029`), a name in other letter case than on disk (`WPHX7064`), a path outside the project (`WPHX8030`) or outside the asset roots, a file that is not `.php` (`WPHX8028`), and a slot with both `Templates.of` and `Templates.external` (`WPHX8004`) are compile errors. wphx never writes or removes the file. The build copies it into `build/wordpress/quiet-notes/` and the ZIP, and the generated-file record names your file as the copy's source (`wphx inspect --why build/wordpress/quiet-notes/single.php`). A hand-written template may call `comments_template()`, so a theme with one also gets the generated `comments.php`.

**Translations.** A template translates its own text with `tr` and `trn`, as plugin code does. `{tr("Latest writing")}` writes `__( 'Latest writing', 'quiet-notes' )`: the text domain is the theme's slug, which `style.css` names as its `Text Domain`. A text can hold the `String` and `Int` values of a record, such as `tr('Results for ${request.searchQuery}')`. HTML and links, such as `content`, `pagination` and `link`, go in the markup next to the text; one inside a text is a compile error (`WPHX7865`). Server HXX escapes the translation, so a `<b>` in a translation shows as text. A sentence with a link in it is translated in parts, because markup inside a translation is not supported. The generated skip link, menu labels, comment count and "Comments are closed." are translatable too, and WordPress translates the theme's name and description from the same file; write those, and the menu descriptions, as plain text, not with `tr`. The theme does not call `load_theme_textdomain()`: WordPress 7.0 calls it for the active theme before it loads `functions.php`, and loads the theme's translations from `wp-content/languages/themes/`, where WordPress.org language packs put them, when a text is first translated. wphx puts no translation files in the theme and writes no `.pot` file: run `wp i18n make-pot` on the built theme. WordPress's own texts, such as the comment form's, come from WordPress's translation of the site language. The Slovenian check covers `tr`; `trn` is checked only in the PHP it compiles to (`_n` with the count), and the plural form only through the generated comment count.

**What is checked.** `scripts/scaffold/test-theme.py`, in the `haxe (scaffold-theme)` CI job, runs the four commands above as this README writes them. It installs the ZIP in WordPress 7.0 and checks that WordPress picks its `index.php`, `single.php` and `page.php` with no PHP notice, that Theme Check reports only the items under the limits below, and that axe-core finds nothing. It also builds Quiet Press (`packages/cli/test/theme`), a theme that fills all seven slots, and compares its pages with the same theme written by hand in PHP. For both themes it requests each generated PHP file by its own URL and requires an empty page. It runs `wp i18n make-pot` on Quiet Press and requires exactly the messages and translator comments written in the test. It then installs a hand-written Slovenian translation, switches the site to Slovenian, and checks the translated texts on four pages, a `<b>` in a translation shown as text, the comment count in the plural form that Slovenian uses for three, the theme's translated name, the same HTML as the hand-written theme, and no report of a translation loaded too early. Then it keeps the `single.php` of Quiet Press in hand-written PHP, and checks that WordPress picks the copied file for every post, that the file renders as written, and that the generated pages still equal the hand-written theme's. `packages/cli/scripts/test-project-api.py` checks each compile error.

**Limits.** Classic themes only: no block themes, `theme.json` or design tokens (`wordpresshx-sdk-084`). Seven slots: WordPress falls back to them for `home.php`, `category.php` and the other specific files. No widgets, custom header or background, theme hooks (`wordpresshx-c9v`), or slots for a plugin's post types (`wordpresshx-5uw`). A hand-written template is not checked for escaping. Theme Check reports three REQUIRED items (no `readme.txt`, no `screenshot.png`, and the `Update URI: false` header, which wphx writes on purpose) and one WARNING (no copyright notice). The WordPress.org directory needs these changed by hand (`wordpresshx-sdk-083.9`). Translations are tested in one language, Slovenian, from hand-written files. Only WordPress 7.0 on PHP 8.4 is tested. [Classic themes](packages/cli/README.md#classic-themes-wordpresstheme) lists the rest.

## What works today

Each plugin capability below is on `main` and runtime-tested in WordPress 7.0 on PHP 8.4, except where its entry says a part is not, and names the check that proves it; the compiler entry at the end names its own tests. "Runtime-tested" is the strongest claim made here; none of these is released or production-supported. Claim records use the evidence terms `inventoried`, `typed`, `generated`, `runtime-tested` and `production-supported`; no earlier term implies a later one. [ADR-001](docs/adr/001-product-and-repository-boundary.md) has the exact rules.

- **Typed WordPress hooks in a `wphx`-built plugin.** A plugin lists its hooks in Haxe, with method references instead of callback strings:
  ```haxe
  WordPress.plugin({hooks: [
    Hook.action(Hooks.init, countInit),
    Hook.filter(Hooks.theTitle, filterTitle, Priority.of(5))
  ]})
  ```
  A wrong parameter type, a wrong argument count, or a duplicate registration is a compile error at the line that causes it (`packages/cli/scripts/test-project-api.py`). The generated PHP uses ordinary `add_action` and `add_filter`, so other plugins can inspect and remove the callbacks. A theme or plugin that calls a filter with too few arguments, or with null, gets the value back unchanged instead of a fatal error. Reviewed hook contracts so far: `init`, `the_title`, `rest_api_init`, `admin_menu` and `admin_init`. The WordPress behavior is checked by `scripts/scaffold/test-plugin-private-wordpress.sh`, which `scripts/scaffold/test-production.sh` runs.
- **Typed contracts for WordPress 7.0 core hooks.** `wordpresshx.CoreHooks` has a contract for 1,494 core hooks: 1,489 generated from the docblocks in the pinned WordPress 7.0 source, and the five reviewed ones. `Hook.filter(CoreHooks.theContent, addFooter)` and `Hook.action(CoreHooks.savePost, rememberSave)` get the same compile-time checks as a reviewed hook, and each field's documentation shows the call, its source line and the arguments it leaves out. A contract takes the documented arguments up to the first one that is not exactly `string`, `int` or `bool`: `save_post` gets `(postId:Int) -> Void` and stops before the `WP_Post`. Contracts are core's docblocks, narrowed where core was seen or read to pass another type. Core passes many `int` arguments, such as database IDs, as strings; an `Int` argument accepts the canonical decimal string of an int (`'42'`, not `'042'`), and your callback gets the int. A runtime recorder checked 635 of 1,180 typed contracts on one single-site install, with the same rule; the rest are unverified. If core passes another type, your callback is skipped with a `_doing_it_wrong` report; declare the hook yourself to replace the contract. An override list of 28 entries does the narrowing, for values such as `'1'` for a `bool`, null, and `'05'`; five of them leave out multisite values that arrive as numeric strings, because the recorder does not run multisite yet. Filters whose value is an array, object or union, dynamic names such as `save_post_{$post->post_type}`, and deprecated hooks have no contract. Re-declaring a covered hook compiles with a warning that names the contract it replaces; declaring one of the five reviewed hooks, a hook as the wrong kind, or a filter whose value is never a `String`, `Int` or `Bool` is a compile error. Checked by `packages/cli/scripts/test-project-api.py` (every contract, hand-written rows, the compile errors and warnings) and `scripts/wordpress-hooks/test.sh`, which regenerates the file from the pinned image, runs the type recorder, and runs a plugin on eight `CoreHooks` contracts and one re-declared hook in WordPress 7.0, where the term hooks get the ID that core passes as `'1'` as the `Int` 1. See [WordPress core hooks](packages/cli/README.md#wordpress-core-hooks-corehooks).
- **Declared contracts for any other hook.** A hook of another plugin, a WordPress hook that `CoreHooks` has no contract for, or the plugin's own hook gets its contract from the type of a static field:
  ```haxe
  public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");
  ```
  `Hook.action(Shop.orderPaid, Shop.onPaid)` then registers a callback with the same compile-time checks as a reviewed hook. A hook name outside lowercase letters, digits and underscores, an argument that is not a named `String`, `Int` or `Bool`, a filter that does not return the type of its first argument, a reviewed hook declared again, `all` or a hook that `_doing_it_wrong()` fires, or one hook declared by two registered fields is a compile error at the declaration or the registration (`packages/cli/scripts/test-project-api.py`). The compiler cannot see the code that fires the hook, so the generated adapter checks every argument when WordPress calls it: an argument of another PHP type skips the callback, the filter value comes back unchanged, and `_doing_it_wrong()` reports it, once even when a listener of that report fires the hook again. An `Int` argument may be the canonical decimal string of an int, as for core hooks, and an `Int` filter's value then leaves the adapter as an int. `scripts/scaffold/test-plugin-rest.py` declares a custom filter and action, fires them in WordPress 7.0 with `apply_filters` and `do_action` as another plugin would, with matching arguments, a decimal text ID and wrongly typed arguments, and refuses rewritten contracts in the plan. See [Declared hooks](packages/cli/README.md#declared-hooks).
- **Typed REST routes.** Each route is one line: a method, a path template, a required permission and a handler.
  ```haxe
  routes: [
    Rest.get("/convert/{grams}", Public, Kitchen.convert),        // convert(grams:Int):Conversion
    Rest.get("/todos/{id}", UserCan(EditPosts), Todos.find),      // find(id:Int):Null<Todo>
    Rest.get("/greetings/{name:[a-z-]+}", Public, Greetings.greet), // greet(name:String):Greeting
    Rest.post("/todos", UserCan(EditPosts), Todos.create),        // create(body:NewTodo):Todo
    Rest.patch("/todos/{id}", UserCan(EditPosts), Todos.update),  // update(id:Int, body:TodoChanges):Todo
    Rest.delete("/todos/{id}", UserCan(EditPosts), Todos.remove), // remove(id:Int, query:RemoveOptions):Todo
    Rest.get("/search", Public, Todos.search)                     // search(query:TodoSearch):Array<Todo>
  ]

  typedef NewTodo = {final title:String; final ?note:String; final tags:Array<String>;}
  typedef TodoChanges = {final ?title:String; final ?done:Bool;} // a PATCH sends only what it changes
  typedef RemoveOptions = {@:default(false) final force:Bool;}   // DELETE /todos/7?force=true
  typedef TodoSearch = {final text:String; @:default(1) final page:Int; final ?done:Bool;}
  ```
  - Each `{value}` in the path is a handler parameter of the same name. Its type gives the pattern WordPress matches: `\d+` for an `Int`, one path segment (`[^/]+`) for a `String`; `{name:pattern}` gives another. Text outside braces is literal.
  - The namespace is the plugin slug and `/v1` (`recipe-cards/v1`), or `restNamespace` in `WordPress.plugin`. The namespaces in which WordPress 7.0 registers its own routes (`wp`, `oembed`, `wp-site-health`, `wp-block-editor`, `wp-abilities`, `batch/v1`) are refused, written or derived from the slug.
  - The permission is `Public` or `UserCan(capability)`. `Capability` lists twelve reviewed WordPress 7.0 capabilities, such as `EditPosts` and `ManageOptions`, and settings pages use the same type; `Capability.custom("manage_recipes")` names another.
  - A write route's handler takes the request's JSON body as a parameter named `body`, after its path values: a record such as `NewTodo`, whose fields have the types an answer has. The generated PHP decodes the body before the handler runs and answers 400 when it is not that record: a field left out, a field of another type at any depth, a field the record does not declare, or a body that is not a JSON object. A `?` field may be left out or sent as null, and reads as null. So the handler reads `body.title` as a `String` with no check of its own, and `body.titel` is a compile error. The PHP equivalent reads `$request->get_json_params()` and checks each value by hand, or declares an `args` schema, which WordPress applies loosely (`"5"` passes as an integer) and to the query string as well as the body.
  - A handler of any method takes the query string's values as a parameter named `query`, after its path values and before its `body`: a record such as `TodoSearch`, whose fields are a `String`, `Int` or `Bool`, or an enum abstract over `String` or `Int`. A field without `?` must be sent, a `?` field may be left out and reads as null, and a field with `@:default(value)` reads that value when it is left out. The route registers each field as a WordPress `args` entry with its type, `required`, `default` and an enum's constants, so WordPress checks and converts the text of the query string (`page=2` is the `Int` 2, `force=true` the `Bool` true) and answers 400 with its own codes, naming the value, before the handler runs, and the REST index describes the route. The generated PHP reads the values from the query string only, checks each type again, and answers 400 for a query value sent in a JSON or form body, which WordPress would check but the handler would not read. So `DELETE /todos/7?force=true` reaches `remove` as `query.force == true`, with no parsing in the handler.
  - Routes with one path and different methods are separate routes, as WordPress keeps them. A logged-in browser's request must carry the REST nonce (`X-WP-Nonce`, as `apiFetch` sends it): WordPress runs a request without one as a visitor's, so a `UserCan` route answers 401, and answers 403 to a forged one. The generated permission check is `current_user_can()`, so it keeps that rule for every method.
  - The handler returns a record or an `Array`, which WordPress sends as a JSON object or array. Inside it a value is a `String`, `Int` or `Bool`, an enum abstract over `String` or `Int` (sent as its value, such as `"publish"`, which must be one of its constants), a record, or an `Array` of these. So a route returns `wordpresshx.api.Post` or `Array<Post>` directly. A handler that returns `Null<Record>` may return null, and the route answers 404 (`wordpresshx_not_found`). The generated adapter checks every value inside the answer, at every depth, and answers 500 for one that does not match.

  A value without a handler parameter, a handler parameter missing from the path, a duplicate route (the same method, also when only the value names differ), a route that an earlier route with the same method matches entirely (such as `/todos/latest` after `/todos/{name}`, or a later `POST /todos/{name}` that WordPress keeps with an earlier `GET /todos/{name}` and so checks before a `POST /todos/latest` declared between them), a `body` on a `GET` route, a `body` that is not a record or holds a type with no JSON form (a `Float`, a `?` field inside a nested record), a record parameter under another name than `body`, `body` before a path value, a body field named like a path value (WordPress would check it against the path value's schema), a `query` that is not a record or has a field that WordPressHx does not read from a query string yet (a `Float`, an `Array`, a record), a query field named like a path value, a body field, or a value that WordPress reads itself (`_fields`, `_method`, `rest_route`), a `@:default` that is not a value of its field's type, `query` after `body` or before a path value, an invalid or core namespace, a pattern that names its own group or closes the value early, a capability that is not a constant, `Capability.custom("exist")` or an object capability such as `edit_post`, and an answer type with no JSON encoding (a `Float`, a nullable or optional value inside the answer, an empty record, `Null<Array<T>>`) are compile errors at the line that causes them (`packages/cli/scripts/test-project-api.py`). Over HTTP the route returns 200 for an allowed user, 401 or 403 for others, 400 for bad input (a malformed, incomplete or ill-typed JSON body, and a query value that is missing, of another type or outside its fixed set included), 404 for a path or a method that does not match, and 404 when a `Null<Record>` handler returns null. A query string cannot override a path value. A browser session's write without the nonce answers 401, with a forged one 403, and a `GET` request that asks for `DELETE` with `_method=DELETE` runs only with the nonce. Checked in WordPress 7.0 by `scripts/scaffold/test-plugin-rest.py` and, for answers that are a `Post`, an `Array<Post>` and a record holding them, by `scripts/examples/test-first-vertical.py`.
- **An admin settings page from one class, whose settings the plugin's code reads.** A settings class lists the settings as fields: the initializer is the default, `String` gives a text field and `Bool` a checkbox, and `@:label` names a field. The option names (the plugin's prefix and the field in snake case), the page slug, the menu entry and the `manage_options` capability are derived. A sanitize method is given only where one is needed, and an optional `intro` names a server HXX function in the markup package that the page prints between its heading and its form.
  ```haxe
  // src/greeting/settings/GreetingSettings.hx: options greeting_settings_text and greeting_settings_shout
  @:structInit final class GreetingSettings {
    @:label("Greeting text") public final text = "Hello";
    @:label("Shout the greeting") public final shout = true;
  }

  // src/greeting/settings/Site.hx
  WordPress.plugin({settings: [
    SettingsPage.of(GreetingSettings, {title: "Greeting settings", sanitize: {text: Greeting.cleanText}, intro: GreetingPage.intro})
  ]})

  // A hook callback, route handler, block render function or intro takes the class after its WordPress values.
  public static function shoutTitle(title:String, settings:GreetingSettings):String {
    return settings.shout ? title + "!" : title; // settings.shuot would be Haxe's "has no field" error
  }
  ```
  The generated PHP uses the WordPress Settings API (`add_options_page`, `register_setting`, `add_settings_field`, `settings_fields`, `submit_button`), so WordPress itself enforces the rules; the intro does not replace or change the form:
  - **Capability:** a user without the capability is refused the page and the save.
  - **Nonce:** `options.php` rejects a save whose nonce is invalid.
  - **Sanitizing:** every setting is registered with a generated sanitize callback, also one without a Haxe sanitize method. A value of the setting's type goes through the method, or is stored as it is; a value of another type, such as an array from `text[]=x`, keeps the stored value. This also applies when other code calls `update_option`.
  - **Escaping:** the stored text is written into the form with `esc_attr`, and server HXX escapes every value in the intro and in a block for its position.

  One generated method per setting reads the stored value as its form field shows it, with the declared default for an option never saved or for a stored value of another PHP type. The default is also registered, so other code calling `get_option` after `init` gets it with its type. Code that stock Haxe compiled receives an instance of the class, and markup code a record, so a value of another PHP type never reaches Haxe code.

  These are compile errors at the line that causes them: unknown metadata on a field, a field without a constant default, a type other than `String` or `Bool`, a field name with digits or two capitals in a row (whose option would not read back), two fields or classes that store one option, a duplicate page slug or title, a sanitize method of the wrong type or for a field the class does not have, a callback that takes a settings class the plugin does not list (or takes it twice, optional, or before a WordPress value), and an intro that does not take its page's class or does not return exactly `ServerMarkup`. The markup package's reflaxe.php compile checks the intro and the render function again. Limits: only text fields and checkboxes; only pages under the Settings menu that require `manage_options`; no help text or sections; renaming a field starts a new option unless `@:option("...")` names the old one. Checked by `packages/cli/scripts/test-project-api.py` (the compile errors about settings, the recorded plan, and the generated PHP against fake WordPress functions) and in WordPress 7.0 by `scripts/scaffold/test-plugin-settings.py`, which `scripts/scaffold/test-production.sh` runs. Over HTTP it checks an administrator, a subscriber, valid and invalid nonces, the stored values, and what a route, a dynamic block on the public page, a filtered title and the intro read: the defaults before any save, nothing stored when the defaults are saved, a cleared text and an unticked default-on box read back as saved, a hostile value escaped in the field, the intro, the block and the route's JSON, an array refused by a setting with and without a sanitize method, and values of other PHP types stored directly reading as the defaults. Recipe Cards reads its settings in its block, its `/card` route and its intro (`scripts/examples/test-first-vertical.sh`).
- **Admin notices from a typed function.** `AdminNotice.of` names the function that returns the message, which is also the notice's condition: an empty message shows nothing. The function takes nothing or settings classes, and returns `String`, plain text that the notice escapes, or, in the markup package, `ServerMarkup`, inline server HXX that may hold a link. A string is never printed as HTML.
  ```haxe
  // Before: add_action( 'admin_notices', ... ) with current_user_can(), get_current_screen() against 'settings_page_sync-board',
  // get_option( 'sync_board_api_key' ) and wp_admin_notice( esc_html__( ... ), array( 'type' => 'warning', 'dismissible' => true ) ).
  WordPress.plugin({
    settings: [SettingsPage.of(SyncSettings)],
    notices: [AdminNotice.of(Sync.missingKey, {type: Warning, dismissible: true, capability: ManageOptions, screens: [Dashboard, SyncSettings]})]
  });

  public static function missingKey(settings:SyncSettings):String {
    return settings.apiKey == "" ? tr("Add an API key to start syncing.") : "";
  }
  ```
  The generated method on `admin_notices` checks the capability and the screen (`dashboard`, `plugins`, or a settings page's `settings_page_<slug>`, from its class) before it calls the function, and WordPress 7.0's `wp_admin_notice()` writes core's notice markup and passes it through `wp_kses_post`. A misspelled type, a screen that is not a listed settings class, a markup function that returns `String`, a text function that returns anything but `String`, a parameter WordPress does not pass, and a capability that every user has or that needs a post are compile errors (`WPHX7350`-`WPHX7379`, and shared codes). Limits: dismissing a notice is WordPress's own, and lasts only until the next page (`wordpresshx-khj.1.89`); one type per notice; only a site's admin screens, and only the Dashboard, the Plugins screen and the plugin's settings pages as named screens; no `additional_classes` or `attributes`. Checked by `packages/cli/scripts/test-project-api.py` (the compile errors, the plan, and the generated methods against fake WordPress functions) and in WordPress 7.0 by `scripts/scaffold/test-plugin-settings.py`: core's exact markup for a text and a server HXX notice, the screens and the capability for an administrator and a subscriber, a hostile setting escaped in both, and neither shown for an empty message. See [Admin notices](packages/cli/README.md#admin-notices).
- **Admin pages with typed forms.** `AdminPage.of` adds a page below Tools whose body is server HXX, such as a table of records. `AdminPage.action(Reschedule)` is the target of a form that sends the class `Reschedule` to a Haxe function:
  ```haxe
  // Before: add_management_page(), current_user_can(), esc_html() and esc_attr() in each cell, wp_nonce_field(), an admin_post_ hook with
  // check_admin_referer(), current_user_can() for the page and for the post, and $_POST, wp_safe_redirect(), and a stored result shown with wp_admin_notice().
  adminPages: [AdminPage.of(TaskPage.render, {capability: EditOthersPosts, load: Tasks.open, actions: [Tasks.reschedule]})]

  @:structInit final class Reschedule {public final task:PostOf<Task>; public final due:String;}
  public static function reschedule(form:Reschedule):ActionResult // {type: Success, message: '${form.task.title} is due ${form.due}.'}
  // in a row of the table that TaskPage.render returns
  <form action={AdminPage.action(Reschedule)}> <input type="hidden" name="task" value={task.id}/> ... </form>
  ```
  The generated PHP checks the nonce, the capability, the type of every submitted value, and that the task exists and the user may edit it before the function runs, then redirects to the page, which shows the result once. `{run: Tasks.clear, capability: ManageOptions}` in `actions` gives one action a capability of its own. A page without a capability, a form without a control for each field, a control that cannot send its field's type, a field that a form cannot send, and a form that no action takes are compile errors (`WPHX7380`-`WPHX7394`, `WPXHXX2060`-`WPXHXX2064`). Limits: the post is of one of the plugin's own post types and is checked with `edit_post`, and for any other record, sent as an `Int`, the action itself must check that the user may change it (`wordpresshx-scso`); `<input>` controls only; pages below Tools only; an action changes post meta with `Posts.update` (below), and other data through WordPress functions declared as externs (`wordpresshx-csw2`). Checked by `packages/cli/scripts/test-admin-pages.py`, and in WordPress 7.0 by `scripts/scaffold/test-plugin-admin-page.py`: a missing and another user's nonce, a user without the capability, a task that the user may not edit, that is gone or that is no task, mistyped values and hostile text are refused, and each gets past the refusal on a copy without its check (a task that the form must not name reaches the function; a deleted one, a PHP error); the page works from the keyboard, and axe finds nothing in the page's own part. See [Admin pages](packages/cli/README.md#admin-pages).
- **Links to the plugin's own admin screens.** Server HXX refuses a relative `href`, and a link typed from the site's root breaks on a site served from a subdirectory and repeats the page slug. `SettingsPage.url(SyncSettings)`, `PostTypes.listUrl(Task)` and `PostTypes.newUrl(Task)` (also for `Post` and `Page`) give a `ValidatedUrl` for an `href` in the markup package:
  ```haxe
  // Before: <a href="/wp-admin/options-general.php?page=sync-board">Open the settings</a>
  <a href={SettingsPage.url(SyncSettings)}>Open the settings</a>
  // PHP: \esc_url( \preg_replace( '<the run-time rule>', '', \strval( \admin_url( 'options-general.php?page=sync-board' ) ) ) )
  ```
  The path holds the page slug or post type name that the registration uses, and `admin_url()` makes the site's absolute admin URL. If an `admin_url` filter returns anything but a plain `http(s)://`, `/` or `#` URL, the link is `href=""` and opens the current page: the generated PHP refuses a `javascript:` or `//host` result, `null`, and a value such as `/"/host` that `esc_url` or the browser would turn into `//host`. The link does not check that the viewer may open the screen, so write it where they can, such as in a notice with `capability: ManageOptions`. A class that `settings` does not list or `postTypes` does not declare, a class or post type not written by its name, and a call outside the markup package are compile errors (`WPHX7327`, `WPHX7980`, `WPHX7050`, `WPHX7981`, `WPHX7703`). Checked by `packages/cli/scripts/test-project-api.py` (the compile errors, and the generated PHP against 56 `admin_url` results on PHP 7.4 and 8.4), and in WordPress 7.0 by `scripts/scaffold/test-plugin-settings.py` (a notice and a settings page intro, hostile `admin_url` filters, and WordPress served from `/blog/`) and `scripts/scaffold/test-plugin-content.py` (an admin footer's links to the task list, Posts, Pages and their Add New screens). Limits: no edit link for one post yet, no link to another plugin's screens, and only in the markup package, so a REST answer, editor code or an email cannot get one yet (`wordpresshx-khj.1.94`). See [Links to the plugin's admin screens](packages/cli/README.md#links-to-the-plugins-admin-screens).
- **A custom post type and its post meta from one class.** A post type class lists the type's meta as fields: `String`, `Int` or `Bool`, with the initializer as the default. The post type name, URL slug, labels, editor features, meta keys and REST schemas are derived.
  ```haxe
  // src/task/board/Task.hx: the post type task_board_task at /task/, meta _task_board_due, _task_board_done, _task_board_estimate
  @:structInit final class Task {
    @:label("Due date") public final due = "";
    public final done = false;
    public final estimate = 1;
  }

  // src/task/board/Site.hx
  WordPress.plugin({postTypes: [
    PostTypes.of(Task, {plural: "Tasks", sanitize: {due: Tasks.cleanDue}, auth: {estimate: ManageOptions}})
  ]})
  ```
  By hand, the same type is a `register_post_type` call with its labels (each one left out reads "Post", as in "Add Post"), and one `register_post_meta` array per value. WordPress accepts each commented line without an error:
  ```php
  register_post_type( 'task', array( 'public' => true, 'show_in_rest' => true, 'supports' => array( 'title', 'editor' ) ) );
  // 'task' without a prefix: another plugin's 'task' type replaces it, or it replaces theirs
  // no 'custom-fields' support: WordPress leaves every meta value out of the REST API and the block editor
  register_post_meta( 'task', '_due', array( 'type' => 'string', 'single' => true, 'show_in_rest' => true ) );
  // no auth_callback on a key that starts with _: WordPress registers __return_false, so the REST API refuses to write it
  register_post_meta( 'task', '_estimate', array( 'type' => 'integer', 'single' => true, 'show_in_rest' => true, 'auth_callback' => '__return_true' ) );
  // no sanitize_callback: update_post_meta() stores any value, such as an array, under an integer key
  ```
  Written correctly, that is 25 labels, a sanitize and an auth callback per value, and activation and deactivation hooks that flush the rewrite rules: the PHP that wphx writes for these 8 lines of Haxe is about 150 lines.
  From the class, wphx adds `custom-fields` support when the type has meta, gives every meta value a sanitize callback and an auth callback, and takes each default and REST schema from the field's type. The name is the plugin's prefix and the class name, because `register_post_type` replaces a type of the same name without a warning; WordPress stores it in every post, so renaming the class, or the plugin slug, hides the existing posts unless `name` keeps the old one. Meta keys start with `_`, so the Custom Fields box, which stores any text whatever the field's type, does not show them; `@:key("...")` names an existing key.
  - **Who may write meta:** by default, only a user who may edit the post, and, for a field in `auth`, who also has that capability; other plugins' capability filters and a network's super admins can change that, as for any plugin. The REST API checks it before it writes or deletes. WordPress skips the check for a value that would store what the stored row holds. A post without a row shows the default, and the block editor sends every meta value whenever it saves a change to one (core-data merges meta edits; checked in WordPress 7.0 by `scripts/scaffold/test-plugin-meta-panel.py`), so a filter of the type's REST updates applies WordPress's own test with the default in place of the row: when the user may not write the field and the post stores no row for it and reads the registered default, a value that would store the default is left out, and nothing is stored for it. Every other value is still refused, also a default sent over a stored row with another value, and so is the default in a REST create. A user who may write a field stores what they send, the default too.
  - **What is stored:** a value of the field's type, through the field's Haxe sanitize method when it has one, and for an `Int` method only a result within Haxe's range. A `Bool` also takes `'1'`, `''`, `'0'`, `1` and `0`, and is stored as `'1'` or `'0'`, so the REST API can reset it with `null`; an `Int` also takes its canonical decimal text. So copied or imported meta keeps its value. Any other value from other PHP code is stored as the default and reported with `_doing_it_wrong()`.
  - **URLs:** activating the plugin registers the types and flushes the rewrite rules, so `/task/<slug>/` works at once; deactivating removes them. An update to an active plugin does not flush: after you add a type, rename its class or change `hasArchive`, deactivate and activate the plugin, or save Settings > Permalinks. Renaming the class changes the URL slug even when `name` keeps the type name.

  **Taxonomies** are empty classes, attached to the post types they name: a class in `postTypes`, or `Post` or `Page` for core's posts and pages, never a string. The same references name a sidebar's post types (a sidebar that names the plugin's own post type in quotes gets a warning that suggests the class).

  **On save.** For code that runs when a post is saved, use `PostTypes.afterSave(Task)`: it runs once for every save of a task, from PHP or through the REST API and the block editor, after WordPress has written the post's terms and meta, and its callback takes the post ID and may take the update flag, `(postId:Int, update:Bool)`. It is WordPress's `wp_after_insert_post`, which runs for every post type, so the generated PHP skips the posts of other types. The other two save actions are for their timing only: `PostTypes.saved(Task)` (`save_post_task_board_task`) runs earlier, before a REST save writes the request's terms and meta, and `PostTypes.restSaved(Task)` (`rest_after_insert_task_board_task`) runs only for a REST save, with whether the request created the post:
  ```haxe
  WordPress.plugin({
    postTypes: [PostTypes.of(Task)],
    taxonomies: [Taxonomies.of(Topic, {postTypes: [Task, Post], hierarchical: true}), Taxonomies.of(Label, {postTypes: [Task]})],
    hooks: [Hook.action(PostTypes.afterSave(Task), Tasks.onSave)] // onSave(postId:Int, update:Bool): read the task with Posts.find(Task, postId)
  })
  ```
  `scripts/scaffold/test-plugin-content.py` checks in WordPress 7.0 that `afterSave` runs once per save, for a REST create and update and for `wp_insert_post` and `wp_update_post` from PHP, with `update` false and then true and the meta that the save wrote (and, through REST, the terms), and not for a core post or for a revision that WordPress saves on the same action; that `saved` sees `update` false on a create and true on an update, before a REST save's meta, and runs from PHP, where `restSaved` does not; and that `restSaved` sees `creating` and the terms and meta that the REST request wrote. See [the three save actions](packages/cli/README.md#post-type-references-and-saved-posts).
  Each taxonomy gets its prefixed name (`task_board_topic`), a URL slug (`/topic/<term>/`), the labels WordPress would make from "Category" or "Tag", WordPress's default capabilities, and the REST API; it is registered before the post types on `init` and with them on activation, and removed on deactivation. Renaming a post type class breaks the taxonomies and sidebars that name it at compile time, where a string would leave a taxonomy attached to nothing.

  A name over 20 characters (WordPress's limit), a name, URL slug or meta key that WordPress uses itself (including a name that is the start of one of its REST routes, such as `media`), two types with one name or URL slug, two fields with one key or with names that differ only in letter case, a field type other than `String`, `Int` or `Bool`, a non-constant default, an unknown `supports` value, a sanitize method of the wrong type, and an `auth` capability that every user has, that nobody has or that needs a post ID are compile errors at the line that causes them, and so are a taxonomy class with fields, a taxonomy name over 32 characters or one that WordPress, another taxonomy or a post type has, and a post type reference to a class that is not a declared post type or written as a string (`packages/cli/scripts/test-project-api.py`, which also runs the generated callbacks against stand-ins on PHP 7.4 and 8.4). `scripts/scaffold/test-plugin-content.py` refuses thirty-two rewritten build plans, installs a plugin with one type, three meta values, a hierarchical and a flat taxonomy and save callbacks in WordPress 7.0 and checks: the registration and the REST schema; terms created through the REST API by an editor (a topic and a child topic) and a contributor (a label), and refused to a contributor (a topic), a subscriber (a label) and a visitor; a task with a topic and a label and a core post with a topic, read back; the save callback run once for a task and not for a post; a contributor creating a task with meta through the REST API; refusals for writes by a user who may not edit the post, by a subscriber, by a visitor and by an editor without the field's capability (also for a delete, and for the default sent over another stored value); saves by an editor and a contributor without it that send the default the task reads (the editor also with every other meta value, unchanged and with one changed), which store nothing for it; each auth callback's own answer when WordPress's filter asks it; out-of-range and non-integer values refused with 400; a reset with `null`; the meta of a published task readable by anyone; values of each type and of wrong types written with `add_post_meta` and `update_post_meta`; the task's URL and archive and the term archives; and that deactivation removes them. Limits: public types and taxonomies with the default capabilities only; meta on the plugin's own types only, single `String`, `Int` or `Bool` values, all in the REST API, so the meta of a published post is public; no term meta or rewrite slugs of your own yet; the block editor's term panels are not checked in a browser; uninstalling keeps the posts and terms. Plugin code reads the posts, their meta and their terms with the reads below. See [Post types and post meta](packages/cli/README.md#post-types-and-post-meta) and [Taxonomies](packages/cli/README.md#taxonomies).
- **Activation, deactivation and uninstall.** A plugin with settings deletes them when a site owner deletes the plugin, with no code: the generated `uninstall.php` deletes exactly the options of its settings, on every site of a multisite network, and never every option that starts with the plugin's prefix, which a plugin such as `recipe-cards-pro` shares with `recipe-cards`. `keepDataOnUninstall: true` keeps them. Method references name what else runs:
  ```haxe
  WordPress.plugin({
    settings: [SettingsPage.of(CardSettings)],
    onActivate: Setup.activate,     // activate(networkWide:Bool, settings:CardSettings):Void
    onDeactivate: Setup.deactivate, // deactivate():Void
    onUninstall: Setup.cleanup      // cleanup():Void, once per site, before the options are deleted
  })
  ```
  The main plugin file registers the first two with `register_activation_hook` and `register_deactivation_hook`, so WordPress's own rules apply: they run after `init`, output is an error, a silent activation skips them, and network activation runs them once, on the main site. A callback in the markup or editor package, one that returns a value, takes an argument other than the `Bool` WordPress passes, or (for `onUninstall`) takes any parameter is a compile error at the reference (`packages/cli/scripts/test-project-api.py`, which also runs the generated `uninstall.php` against fake WordPress functions for a 201-site network and a throwing callback). `scripts/lifecycle/test-wordpress.sh` checks a probe plugin in WordPress 7.0 on a single site and on a three-site subdirectory network: each callback runs once with what WordPress passes, deletion removes the settings options and the callback's own option and keeps another plugin's option with the same prefix, and on a site where the Haxe runtime cannot start the options are still deleted and the skipped callback is logged. `scripts/examples/test-first-vertical.sh` checks that deleting Recipe Cards removes its two options. Limits: the list of WordPress's own options that a setting may not use is the 256 names the WordPress 7.0 source names literally (`CoreOptions.hx`, generated from the pinned image and checked in CI) plus known prefixes and suffixes, so a name core builds another way is not covered; on a network, an exception from `onUninstall` stops the uninstall with the later sites uncleaned and the files kept, and deleting again runs it again on the first sites, so it must be idempotent; no versioned upgrade routines (`wordpresshx-khj.1.55`); and no typed API to write options, schedule cron events or add roles, so callbacks use their own externs for that (`wordpresshx-khj.1.56`). See [Activation, deactivation and uninstall](packages/cli/README.md#activation-deactivation-and-uninstall).
- **Display text in the site's language.** `tr` and `trn` from `wordpresshx.I18n` take the English text as a literal, with `$name` values, and write WordPress's own `__`, `_x`, `_n` or `_nx` call with the plugin's slug as the text domain, in PHP and, in the editor package, from `@wordpress/i18n`, so `wp i18n make-pot`, `make-json` and WordPress.org language packs work as for any plugin:
  ```haxe
  <p>{trn(minutes, 'Ready in $minutes minute', 'Ready in $minutes minutes')}</p>  // \_n( 'Ready in %1$d minute', ... )
  tr('$dish (recipe)', {context: "post title"})                                    // \_x( '%1$s (recipe)', 'post title', ... )
  ```
  Each value becomes a numbered placeholder, typed `%1$s` or `%1$d` from its Haxe type. Server HXX and the generated settings page escape the translated text, and React prints it as text in the editor; a filter's result is printed as WordPress prints that filter, which for `the_title` is as it is. A settings page's title, menu title and labels are translated with no code. A text that is not a literal, a `printf` conversion written by hand, a `Float` or possibly null value, an expression other than a name or field chain, a `trn` count that is not an `Int`, and, in PHP, a call in a field initializer or `__init__` (which can run before WordPress may load translations) are compile errors (`packages/cli/scripts/test-project-api.py`). `scripts/examples/test-first-vertical.sh` runs `wp i18n make-pot` on Recipe Cards and finds exactly the hand-written list of messages, in PHP and the editor script, then shows the plugin in German from a hand-written translation (`.mo`, and `make-json`'s file for the editor script) whose `<b>` and `&` appear as text, on the site, the settings page and the block's edit view in Playwright, while WordPress reports no translation loaded too early; `scripts/examples/test-editor-examples.sh` does the same for the editor-sidebar example's panel. Limits: wphx writes no `.pot` or JSON file, translator comments are missing for texts with values in plugin code that stock Haxe compiles (`wordpresshx-khj.1.54`) and, until Genes' typed leading comment lands, in the editor package, and a translation that names a placeholder the text lacks makes PHP 8's `sprintf` throw. [`packages/cli/README.md`](packages/cli/README.md#translations-tr-and-trn) has the rules.
- **Reading posts and the site's name from plugin code.** Hook callbacks, route handlers, settings sanitizers and loaders call `wordpresshx.api`, whose signatures use only Haxe types:
  ```haxe
  final posts = Posts.query({limit: 5});   // Array<Post>: the newest published blog posts
  final post = Posts.get(id);              // Null<Post>
  final site = SiteInfo.name();            // the site title
  ```
  A `Post` has `id`, `type`, `status`, `title` (the raw stored title, without the `the_title` filters), `slug` and `link`. A wrong argument type, an unknown query field, or a status compared with a misspelt string is a compile error at that line. A post that is not published is returned only to a user who may read it (`read_post`, the check WordPress's REST posts endpoint makes for one post), so a public route cannot show a draft to a visitor; a query for drafts or private posts asks WP_Query for only those the user may read, so an author gets a full page of their own drafts. Only posts and pages with the five core statuses are returned, never attachments, revisions, trashed posts or other types. A value of the wrong type from WordPress is dropped or read as `""`, never passed on. Checked by `packages/cli/scripts/test-wordpress-api.py` (the compile errors; that the public types type without PHP and are the same in the target-less and the PHP compile; and the PHP code against fake WordPress functions that return values of every wrong type, on PHP 7.4 and 8.4) and by `scripts/examples/test-first-vertical.py`, which checks three Recipe Cards routes in WordPress 7.0 against stored published, draft, private and trashed posts, a page, an attachment, a revision and a custom-type post, for a visitor, a subscriber, an author, an administrator, and the administrator's cookies without a REST nonce. Limits: two site options, no dates; the markup package reaches it only through a loader (below). [`packages/cli/README.md`](packages/cli/README.md#reading-wordpress-from-plugin-code-wordpresshxapi) has the details.
- **Reads for an import, and a post's content.** An import runs without a user, so the reads above give it only published posts. The reads that ask no permission say so in their name, as the writes do, and find a post by its id, its slug or one post meta value, whatever its status:
  ```haxe
  final known = Posts.findWithoutPermissionCheck(Item, {meta: {number: row.number}});
  final stored = if (known == null) {
      Posts.createWithoutPermissionCheck(Item, {title: row.title, content: row.text, meta: {number: row.number}}).match(Created(_));
  } else {
      Posts.updateWithoutPermissionCheck(known, {title: row.title, content: row.text}).match(Updated(_));
  };
  ```
  No read of a post returns its content. `Posts.storedContent(post)` gives the stored text to a user who may edit the post, and `Posts.renderedContent(post)` the rendered HTML to one who may read it and has given its password, as core REST does. The two have different types: server HXX prints rendered content as HTML, filtered by `wp_kses_post`, and always escapes stored text. Checked in WordPress 7.0 by `scripts/scaffold/test-plugin-content.py`: the import run twice, each read of each status for five kinds of user, an append that keeps quotes, backslashes and block comments, and each check taken out of a copy, which then lets the draft, the protected text or a script through. See [an import](packages/cli/README.md#code-without-a-user-an-import) and [the content of a post](packages/cli/README.md#the-content-of-a-post-storedcontent-and-renderedcontent).
- **Typed writes of posts.** `Posts` creates, changes, trashes and deletes posts of the plugin's own types, and WordPress's posts and pages:
  ```haxe
  return switch Posts.create(Task, {title: form.title, status: Publish, terms: {taxonomy: Topic, slugs: ["kitchen"]}, meta: {due: form.due}}) {
      case Created(task): {type: Success, message: '${task.title} is due ${task.meta.due}.'};
      case Refused: {type: Error, message: "You may not add a task."};              // nothing was written
      case Failed(_): {type: Error, message: "WordPress did not store all of it."};
  };
  ```
  In PHP, `wp_insert_post()` asks nobody whether the user may do this, removes backslashes from text that was not slashed, and leaves out terms that the user may not assign without a word. Here an unknown field or status, a taxonomy that the post type does not have, a value of another type and a result that nothing uses are compile errors. Every permission is asked before the first write, by the capability names of the post type; code without a user, such as a cron job, calls `Posts.createWithoutPermissionCheck`. A save callback does not run for a save that it makes itself. `scripts/scaffold/test-plugin-content.py` checks in WordPress 7.0 that hostile text reads back, and that each refused write changes nothing and goes through on a copy without its check. Limits: no author, date, excerpt or featured image, no scheduling, no restoring from the trash, and no categories or tags. See [Writing posts](packages/cli/README.md#writing-posts-posts).
- **Typed reads of the plugin's post types, post meta and terms.** `Posts.find` and `Posts.list` take a post type class (or `Post` or `Page`), and `Terms.forPost` a taxonomy class; the meta comes back as an instance of the class, each field with its type:
  ```haxe
  final task = Posts.find(Task, id);                  // Null<PostOf<Task>>: task.meta.done is a Bool
  final found = Posts.list(Task, {page: 2, orderBy: Title, order: Asc,
      term: {taxonomy: Topic, slug: topic}, meta: {done: false}});  // found.posts, found.total, found.pages
  final topics = Terms.forPost(Topic, task);          // Null<Array<Term>>
  ```
  The call writes the ordinary `WP_Query` arguments (`post_type`, `post_status` with `perm`, `posts_per_page`, `paged`, `orderby` with the id as a tiebreak, `s`, `tax_query`, `meta_query` with `IN` and `BINARY`, and `NOT EXISTS` for a field's default) from the names that `PostTypes.of` and `Taxonomies.of` derive. A field the class does not have, a taxonomy that is not attached to the post type, a post type written as a string, or a value of another type than the field's is a compile error at that line. Reads run as the current user, as `WP_Query` does: a post that is not published is returned only to a user who may read it, and a visitor gets published posts only; meta `auth` governs writes, so a `Public` route that returns `meta` publishes it. A missing post is null, an empty list is `{posts: [], total: 0, pages: 0}`, and a page past the last counts the total again, as core REST does. Meta values are the stored ones, decoded with the sanitize callbacks' rules: no row or a value in another form reads as the field's default. `scripts/scaffold/test-plugin-queries.py` checks 31 lists in WordPress 7.0 for a visitor and users of each role against hand-written results and against the same query written by hand with `new WP_Query`, single reads with their meta, link, date and terms, and that the list's queries do not grow with its posts. A title and a term name are text that WordPress stores as HTML ("Fish & Chips" as `Fish &amp; Chips`): server HXX shows them correctly, because `esc_html` and `esc_attr` keep the stored `&amp;`, and the same lane checks this in a block's markup. Limits: one term and one meta equality filter; no ordering by meta and no other `WP_Query` argument; a post type class is not a REST answer yet, so a route copies its fields into a record; a route answers a title or a term name as stored, as core REST does, so browser code must decode its character references before it shows it as text. See [The plugin's post types](packages/cli/README.md#the-plugins-post-types-postsfind-postslist-and-termsforpost).
- **Server HXX with escaping by position.** A Haxe function declared to return `ServerMarkup` can return markup directly, for example `return <a href={url}>{title}</a>;`. Every value goes through the WordPress escaper for where it appears:
  - text: `esc_html`;
  - attributes: `esc_attr`;
  - URL attributes: `esc_url`, which accept only a validated URL type;
  - allowed rich HTML: `wp_kses_post`.

  Markup supports `<if>`/`<elseif>`/`<else>`, `<for>` over a list of strings or of records, and numbers in text. In a plugin, a list reaches markup as a list of records or an `Array<String>` from a loader, or from a helper method that returns one. Event handlers, inline styles, `<script>` and Interactivity `data-wp-*` attributes are compile errors. Checked by `packages/hxx/scripts/test-server.sh` and, with hostile input in every position, by `packages/hxx/scripts/test-server-wordpress.sh`.
- **Server HXX in a `wphx`-built plugin.** A plugin project keeps its server HXX in the package `<package>.markup`, and a filter callback there can return `ServerMarkup` to WordPress:
  ```haxe
  // src/typed/news/markup/TitleBadge.hx
  public static function decorate(title:String, postId:Int):ServerMarkup {
    return <span class="typed-title" data-title={title}>{title} <small>#{postId}</small></span>;
  }

  // src/typed/news/Site.hx
  WordPress.plugin({hooks: [Hook.filter(Hooks.theTitle, TitleBadge.decorate)]})
  ```
  `wphx build` compiles the markup package through reflaxe.php into readable PHP classes in the plugin's own namespace (`Typed\News\Markup`), so two plugins can load the same Haxe helper class without a name collision. That compile also checks that every registered markup callback returns `ServerMarkup` there, so the adapter hands WordPress only the lowerer's escaped markup, and a project module cannot replace the SDK's escaping code (project compiler macros are outside this guarantee, per ADR-012). Code in the package that reflaxe.php does not compile yet, and other plugin code that uses the package, are compile errors at the line that causes them. A hook callback cannot take a `ServerMarkup` parameter, because a PHP caller can pass any string. Checked by `scripts/scaffold/test-plugin-markup.py`, which `scripts/scaffold/test-production.sh` runs: two builds are byte-identical, the generated PHP matches goldens reviewed by hand, and its WordPress 7.0 lane runs two such plugins side by side and renders `the_title` with hostile input escaped in text, attribute, and URL positions. Limits: only `the_title` among the reviewed hooks takes a `ServerMarkup` result, and `wphx dev` with a markup package is untested.
- **Blocks declared with the plugin.** `WordPress.plugin({blocks: [...]})` lists the plugin's Gutenberg blocks, each one `Blocks.staticBlock` or `Blocks.dynamicBlock` call. The first argument is the block's attributes class. The edit view (and a static block's save view) is browser HXX in `<package>.editor`; a dynamic block's render function is server HXX in the markup package and takes the attributes as one value of that class:
  ```haxe
  // src/typed/cards/Site.hx
  WordPress.plugin({
    blocks: [
      Blocks.dynamicBlock(Card, {title: "Typed card", category: Widgets, edit: CardEditor.edit, render: CardView.render}),
      Blocks.staticBlock(Note, {title: "Typed note", category: Text, edit: NoteViews.edit, save: NoteViews.save})
    ]
  })

  // src/typed/cards/Card.hx: one attribute per field, each initializer its default
  @:structInit final class Card {
    public final title = "Untitled";
    public final count = 3;
  }

  // src/typed/cards/markup/CardView.hx
  public static function render(card:Card):ServerMarkup {
    return <section class="typed-card" data-title={card.title}><h2>{card.title}</h2><p>{card.count} items</p></section>;
  }
  ```
  The blocks are named `typed-cards/card` and `typed-cards/note`: the plugin slug and the attributes class name in lowercase words joined by hyphens (`FAQItem` gives `faq-item`). WordPress stores the name in every post that uses the block, so `name: "typed-cards/card"` keeps it when the class is renamed; `wphx build` reports the names it registers. `wphx build` compiles the views with Genes, writes each block's `blocks/<name>/block.json`, bundles one editor script, `editor/editor.js`, that registers every block, with `@wordpress/scripts`, and registers each block with `register_block_type` on `init`. The script's `editor.asset.php` is the official one with the handle `wphx-<slug>-editor` added, so WordPress 7.0 registers the script once for all of the plugin's blocks and the editor loads it once. A dynamic block's `render_callback` is a generated adapter: it checks each attribute's type (an `Int` must be a PHP int within Haxe's 32-bit range), uses the `block.json` default for a missing one, and passes them to the render function as one value. For a value of another type it renders nothing and calls `_doing_it_wrong`, so a raw attribute value never reaches the page. Every dynamic block gets core's block wrapper attributes on the root element of its markup, as a render.php gets them from `get_block_wrapper_attributes()`: the generated `wp-block-*` class, the additional CSS class, and the classes and styles of its `supports` (align, colors, spacing and the others), so the front end shows what the editor shows; core's own `supports: {className: false, customClassName: false}` turns them off. Each `return` of a render function therefore gives one element at the top of its markup, or `Markup.empty()` to render nothing, which the compile of the markup package checks at the return. Checked in WordPress 7.0 against a hand-written render.php for the same `block.json` (`scripts/scaffold/test-plugin-blocks-wordpress.sh`) and in Recipe Cards and its PHP twin.

  Compile errors at the line that causes them include: two blocks with one name or one directory; a render function that is outside the markup package, does not take the attributes class first, or does not return `ServerMarkup`; a dynamic block's attributes class that is not a `@:structInit final class` of public `String`, `Int` and `Bool` fields with constant defaults, so a private field, a method, an enum, a `ServerMarkup` field or another type that stored attributes could not safely fill is refused at the field; a view of the wrong attributes class or outside the editor package; a static block with `render`; and an unknown `block.json` field. The server compiles see the editor package as empty classes, and the editor compile sees the markup package the same way, so `Site.hx` can import a view or a render function by name; other code that uses the other side's package fails with an error that names it. A member that the stand-in classes miss (they read the file's text for `static` names) gets Haxe's own "has no field" error instead.

  **Block context, inner content, assets and preview.** A dynamic block names a context class, and its render function takes the record after the attributes:
  ```haxe
  // src/typed/cards/CardContext.hx: block.json gets "usesContext": ["postId", "postType", "queryId"]
  @:structInit final class CardContext {
    public final postId = 0;     // the post the block is shown with, from render_block() or a Query Loop item
    public final postType = "";
    public final queryId = 0;    // from a Query Loop block around it
  }

  // src/typed/cards/markup/CardView.hx
  public static function render(card:Card, context:CardContext, content:BlockContent):ServerMarkup {
    return <section class="typed-card"><h2>{card.title}</h2><p>Post {context.postId}</p>{content}</section>;
  }
  ```
  By hand, the same block lists `"usesContext": ["postId", "postType", "queryId"]` in `block.json` and reads `$block->context['postId'] ?? 0` in its render.php, whatever type another block or filter put there, and a name in `usesContext` that the code does not read, or a read that `usesContext` does not list, fails silently. Here the adapter checks each value against the field's type (an `Int` within 32 bits), uses the field's default when WordPress gives none, and renders nothing with `_doing_it_wrong()` when a value has another type; `postId` and `postType` and `queryId` must have WordPress's types, and `postID` or `post_id` is a compile error. A `BlockContent` parameter gets the markup WordPress rendered for the block's inner blocks, which server HXX writes as it is, and only in element text. `style: "assets/card.css"` publishes a stylesheet of the project's asset root as the block's `style`, which WordPress loads in the editor and on the front end. `viewScript: CardFront.start` runs a function of the editor package from the plugin's view script `view/view.js` (handle `wphx-<slug>-view`). **The view script is one script for all the plugin's blocks: WordPress loads it on any page that shows a block with a view script, and it then runs the view functions of every such block of the plugin, including on a page that shows only another of them.** In the edit view, `ServerPreview.of(props)` shows the block as the server renders it for the attributes being edited, through WordPress's own `ServerSideRender`. Checked in WordPress 7.0 by the same lane: context given, missing and mistyped, inside a Query Loop, and inner content (a paragraph, a nested card), each against a hand-written render.php or expectation; the stylesheet and view script registered under their own handles, loaded on the page with the card and not on one without (with the lane's block theme), and the view script run; and in Playwright the preview of the server's markup, with a hostile title escaped, following a changed title.

  Limits: a dynamic block's attributes and context values are `String`, `Int` or `Bool` only; context names are Haxe identifiers, so a namespaced one such as `acme/tone` cannot be read, and loaders get no context yet; a block's views may not use `wp-editor` (`PluginSidebar`), which WordPress refuses in the widgets editor, where it loads block scripts too (`WPHX3504`), and the view script may not use the block editor's packages (`WPHX3504`). Because the blocks share one script, unregistering one block on the server leaves its editor registration in place while another block of the plugin keeps the script loaded. `wphx dev` with blocks is untested.

  **Blocks that hold blocks.** A static block's edit view shows its inner blocks with `InnerBlocksProps.edit`, its save view writes them with `InnerBlocksProps.save`, and `parent`, `ancestor` and `allowedBlocks` name the plugin's blocks by their attributes classes and WordPress's blocks by name:
  ```haxe
  // src/typed/cards/Site.hx
  Blocks.staticBlock(CardList, {title: "Card list", category: Design, allowedBlocks: [Card], edit: CardListViews.edit, save: CardListViews.save}),
  Blocks.staticBlock(Card, {title: "Card", category: Design, parent: [CardList], edit: CardViews.edit, save: CardViews.save})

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
  By hand, the same two blocks write `"acme/card"` in the list's `block.json` (`"allowedBlocks"`), `"acme/card-list"` in the card's (`"parent"`), and the card's name again in each `useInnerBlocksProps` template entry (`["acme/card", {title: "First card"}]`), and each mistake fails without a word in the editor: a misspelled or renamed name makes the inserter stop offering the card, a template attribute such as `titel` is dropped, and a save view that forgets `useInnerBlocksProps.save` drops the cards when the post is saved. Here a reference is the attributes class, a `CoreBlock` name such as `Paragraph` (one for each `block.json` block of WordPress 7.0, no import needed), or another plugin's block as `ForeignBlock.named("woocommerce/product-image")`, checked for its form, template attributes are checked as `EditAttributes.set` checks them, the lock and the orientation are enums, and the compile refuses a block named by string or that is no block of the plugin, a bare name such as `Quote` that is also a plugin block's class, a block that admits blocks or is another's `parent` but shows none, inner blocks that the save view does not write, and a template entry that the plugin's own `allowedBlocks` and `parent` would not let an author insert there. The calls are WordPress's `useInnerBlocksProps(useBlockProps(...), {template, templateLock, orientation})` and `useInnerBlocksProps.save(...)` unchanged, and `block.json` gets the names, which the inserter reads. Checked by `packages/cli/scripts/test-editor-entry.py` (the relations in `block.json`, the generated calls, and 45 compile errors about blocks that hold blocks at their positions, of the test's 192) and in WordPress 7.0 by `scripts/scaffold/test-plugin-inner-blocks.py`: WordPress registers the relations and gives them to the editor; in Playwright, with React's development build and a clean console, a block picked in the inserter lands only where the relations admit it, and the inserter does not list it where nothing admits it (two levels down for an `ancestor`), templates fill new blocks, a locked template allows content edits only, undo and redo step through an insertion, the stored posts, a reload and the public pages match hand-written markup, a duplicated list keeps its tree, a copied card pastes into a card list and not at the root, a container with `allowedBlocks: []` admits only children whose `parent` names it, a dynamic shelf stores its paragraphs inside its comment, reloads valid and prints them on the public page through its render function, and fails the build with `WPX6140` when that function takes no `BlockContent`, a post stored with a block outside `allowedBlocks` keeps it, and a deprecation migrates a block's earlier saved form with its inner blocks. A dynamic block holds inner blocks the same way: it saves them (WordPress's `InnerBlocks.Content`, so one without inner blocks stays a self-closing comment), and its render function, which then must take them as `BlockContent` (`WPX6140` otherwise, at the edit view), prints what WordPress rendered from them. Limits: the builds of `wphx build` and `wphx dev` report `WPX6140`, the editor's own diagnostics do not; a template holds only the plugin's blocks and WordPress's; the template check reads only the plugin's own lists (not those of WordPress's blocks, and no `ancestor`), and is stricter than WordPress, which checks no template; a template gives no attributes to WordPress's blocks; the edit view cannot narrow `allowedBlocks` by an attribute; no controlled inner blocks.

  Block styles are typed too: `styles: [{name: "plain", label: "Plain", isDefault: true}, {name: "framed", label: "Framed"}]` is `block.json`'s `styles`, where a name that is not a plain class name (a space splits it into two classes), a name written twice (the editor keeps the first), a second default (the editor shows the first) or styles on a block without the `className` attribute (a chosen style is not saved) is a compile error, where WordPress fails silently. Checked by `packages/cli/scripts/test-editor-entry.py` (static and dynamic blocks, 21 compile errors) and in WordPress 7.0 by the `supports` lane on a static block: the Styles panel lists the styles with the default chosen, choosing one adds `is-style-<name>` in the editor, the stored post and the public page, and a block left at the default stores no class. Limits: a style's CSS goes in the block's `style` stylesheet (`inline_style` and `style_handle` are not typed); no styles for WordPress's or other plugins' blocks.

  Block variations are typed too: `variations: [{name: "note", title: "Note panel", attributes: {tone: "note"}, innerBlocks: [Template.block(Paragraph)], isActive: ["tone"], isDefault: true}, {name: "quiet", title: "Quiet panel", attributes: {tone: "quiet"}, scope: [Transform], isActive: ["tone"]}]` is `block.json`'s `variations`. By hand, WordPress drops a misspelt attribute when the variation is inserted, stores a value of the wrong type and reads it back as the default after a reload, never shows a variation as active when `isActive` names an attribute that the variation does not set, never creates the inner blocks of a variation that only the toolbar offers, and offers a variation with a misspelt `scope` nowhere. Here each attribute value is checked against the block's attributes class as `EditAttributes.set` checks it, `innerBlocks` are `Template.block` entries under a template's insertion rules, `scope` is the enum `VariationScope` (`Inserter`, `Block`, `Transform`), `isActive` must name attributes that the variation sets, and inner blocks need the `Inserter` scope, so each of those mistakes is a compile error (`WPX6036`, or the template codes). Checked by `packages/cli/scripts/test-editor-entry.py` (a static and a dynamic block, 53 compile errors) and in WordPress 7.0 by the `supports` lane on a static block with three variations: WordPress registers them and gives them to the editor; the inserter lists the two of the inserter scope and not the block, which the default variation replaces; inserting each gives its attributes and inner blocks; the toolbar's switcher is labelled with the active variation and offers the other transform variations; choosing one keeps the inner blocks; and the stored post, a reload and the public page match hand-written markup. Limits: `isActive` takes attribute names only (no function or object path); a variation sets only the block's own attributes, not those that supports add, such as `className`; no `category`, `keywords` or `example` (`wordpresshx-sdk-065.16`); no variations for WordPress's or other plugins' blocks; a dynamic block's variations are checked at compile time only. In `Site.hx`, write `Template.block` without an import, as `Paragraph` is written: the server compile also reads `Site.hx` and has no Gutenberg types, so importing `Template` there fails `wphx build` with `Type not found`.

  Block transforms are typed too: `transforms: {from: [{block: Label, transform: LabelTransforms.merge}]}` on a static block is a `transforms` object of WordPress's `registerBlockType`, written into the editor script (not `block.json`). `block` names another block of the plugin by its attributes class, and the function maps one block's attributes class to the other's; a function of an array, such as `(labels:Array<Label>) -> LabelList`, merges several selected blocks into one (`isMultiBlock`), and the new block keeps the replaced block's inner blocks. By hand, a misspelt block name, a dropped attribute, a forgotten `innerBlocks` or a transform that another always wins over fails without a word in the editor; here a class that no block has, a function of the wrong type, a transform into the block itself, WordPress's or another plugin's block, rich text (the editor holds it as a `RichTextData` value), a transform that would lose inner blocks or whose target's locked template would replace them, a target that the editor never offers, and a transform that another always wins over are compile errors (`WPX6037`). Checked by `packages/cli/scripts/test-editor-entry.py` (the `registerBlockType` calls against hand-written ones, 28 compile errors) and in WordPress 7.0 by the `supports` lane: the toolbar's "Transform to" lists each target, one or two labels merge into a list of their labels, a list becomes a label of its first label, a panel becomes a frame that keeps its blocks, undo restores the blocks, and the stored post, a reload and the public page match hand-written markup. Limits: only `block` transforms between this plugin's blocks (no `raw`, `shortcode`, `prefix`, `enter`, `files` or `ungroup`, no `isMatch` or `priority`); WordPress's blocks wait for typed core attributes (`wordpresshx-sdk-065.6`); a dynamic block declares no transforms yet; no transform from a block with a rich-text attribute, even one the function does not read (`wordpresshx-sdk-065.20`); the target gets the source's inner blocks as they are, without a check of its `allowedBlocks` or of their `parent`; `wphx build` and `wphx dev` report a transform that would lose inner blocks, whose target's locked template would replace them, or whose target the editor never offers, the editor's own diagnostics do not.

  Block supports are typed too. `layout` lays out the blocks a block holds, and `spacing` lets an author set its padding and margin on the sides it names:
  ```haxe
  Blocks.staticBlock(Row, {title: "Flex row", category: Design,
    supports: {layout: {type: Flex, flexWrap: NoWrap, justifyContent: Center, allowOrientation: false},
      spacing: {padding: [Top, Bottom]}},
    edit: RowViews.edit, save: RowViews.save})
  ```
  By hand that is `"supports": {"layout": {"default": {"type": "flex", "flexWrap": "nowrap", "justifyContent": "center"}, "allowOrientation": false}, "spacing": {"padding": ["top", "bottom"]}}`, where WordPress ignores a misspelt value, a property of another layout type or a justification that the orientation does not offer without a word. Here the values are names, without an import, and the compile refuses those mistakes, a setting that the layout type does not read, sides mixed with axes, a layout on a block that holds no blocks or on a dynamic block, and a save view whose inner blocks sit in an element without a class, which WordPress needs to find the element that gets the layout classes. Checked by `packages/cli/scripts/test-editor-entry.py` (the `block.json` supports of the four layout types and spacing, and 24 compile errors) and in WordPress 7.0 with Twenty Twenty-Five by `scripts/scaffold/test-plugin-block-supports.py`: WordPress registers the supports; the row's Layout panel shows the justification and wrap controls and no orientation control, the gallery shows its minimum column width, and padding and margin offer only the vertical sides; the layout classes and computed styles reach the element that holds the blocks, in the editor and on the public page, with the layout rules WordPress writes; and the box's spacing is stored and written as inline styles, against hand-written markup. Limits: `shadow`, `background` and `position` are not typed yet (`wordpresshx-sdk-065.11`), and a dynamic block cannot have `layout` yet (`wordpresshx-sdk-065.12`). The constrained and flow layouts, `blockGap`, and the `allow` settings other than `allowOrientation` are checked at compile time only. Flow and constrained controls, the content width, and `blockGap` depend on the theme's `theme.json` (`settings.layout`, `settings.spacing.blockGap`). A classic theme shows none of them. Flex and grid work in any theme.

  Checked by `scripts/scaffold/test-plugin-blocks.py` and `scripts/scaffold/test-plugin-dynamic-block.py`, which `scripts/scaffold/test-production.sh` runs, by `packages/cli/scripts/test-project-api.py` (the compile errors and the stand-in classes) and by `packages/cli/scripts/test-editor-entry.py` (the editor compile). Two builds of a project are byte-identical, and undeclared environment such as `BROWSERSLIST` does not change the bundle. In WordPress 7.0, a plugin with a dynamic and a static block registers both with one editor script under its handle and its `editor/editor.js`. Playwright inserts both through the block inserter, fills them in and publishes; the post stores the dynamic block's attributes and the static block's HTML, the public page shows both, and the editor loads the script once. The same site checks that `render_block()` renders hostile attributes escaped and mistyped ones as nothing, and that editing the dynamic block's attributes in the editor changes the public page.
- **WordPress data in server HXX, through a typed loader.** Markup cannot call WordPress, so a dynamic block or a settings page intro names a loader, private-runtime Haxe that may use `wordpresshx.api`, and its markup function takes the loader's typed result after the attributes:
  ```haxe
  Blocks.dynamicBlock(LatestRecipes, {..., load: Kitchen.newest, render: LatestRecipesList.render})
  // Kitchen.newest(block:LatestRecipes):Array<Post>, which calls Posts.query({limit: block.count})
  // LatestRecipesList.render(block:LatestRecipes, posts:Array<Post>):ServerMarkup, with <for {post in posts}>
  ```
  A result is a record of `String`, `Int`, `Bool` and enum abstract fields, an `Array` of such records (so `Array<Post>`), or an `Array<String>`. It holds no `ServerMarkup`, `ValidatedUrl`, `KsesHtml` or other abstract over `String`, except a post's `RenderedContent`, which markup filters: stock Haxe in the private runtime could make one from any string without the checks markup trusts, so a post title reaches markup as `String`, and server HXX escapes it. The generated adapter rebuilds the result field by field, checks every value (a 32-bit `Int`, an enum value among its constants), and renders nothing, reporting through `_doing_it_wrong`, when one does not match. A loader in the markup package, a refused result type, and a render function or intro that does not take the result with exactly the loader's type are compile errors at that line; the private compile and the reflaxe.php compile check both sides again against the plan. Checked by `packages/cli/scripts/test-project-api.py` (28 compile errors, rewritten plans on the private and the markup side, and the generated block and settings page adapters against fake WordPress functions that return a null list, an `Int` outside 32 bits, a numeric string, a missing field and statuses outside the enum, the block's on PHP 7.4 and 8.4), by `scripts/examples/test-first-vertical-build.py` (a loader rewritten in the plan, and a render function typed differently in the reflaxe.php compile, both refused) and in WordPress 7.0 by `scripts/examples/test-first-vertical.py`: Recipe Cards' "Latest recipes" block lists the newest published posts on public pages for a visitor, a subscriber, an author with drafts and an administrator, with a password-protected post's title as core REST lists it, never a draft, pending, scheduled, private, trashed or page post, with a `<script>` title escaped as text. A settings page intro's loader is checked by the compile errors, by its generated adapter against fake WordPress functions, and in WordPress 7.0 by `scripts/scaffold/test-plugin-content.py`, where it returns the hostile texts of post meta as an `Array<String>` and the page shows them as text. Limits: no block context (the current post), no caching, one loader per block or intro, no nested records or lists inside a record, and no links or rich HTML in a result yet.
- **Editor sidebars, meta panels, data stores and onLoad code.** `WordPress.plugin({editor: [...]})` lists what the plugin adds to the block editor besides blocks: `Editor.sidebar(view, {title, postTypes})` adds a sidebar with its Options-menu entry, named after the plugin slug and the view's class (`todo-readiness-runway`) and titled with a literal that `__` translates with the plugin slug; `Editor.metaPanel(postType, {title, controls})` adds a panel that edits a post type's meta, with a control of your own or none for any field; `Editor.store(field)` registers a typed `@wordpress/data` store; `Editor.onLoad(function)` runs a function when the editor loads.
  ```haxe
  // examples/todo-data-store-lab/src/todo/lab/Site.hx
  WordPress.plugin({
    editor: [
      Editor.store(TodoStore.store),
      Editor.onLoad(TodoStore.watch),
      Editor.sidebar(TodoPanel.render, {title: "Todo data-store lab", postTypes: ["post"]})
    ]
  })
  ```
  ```haxe
  // Before, besides the meta that PostTypes.of registers: registerPlugin() with a PluginDocumentSettingPanel that renders
  // only in the post type's editor; useEntityProp() and three controls, a TextControl, a number TextControl with its
  // range check and a ToggleControl, each edit merged into the whole meta record so that Redo keeps the other fields;
  // a block_editor_settings_all filter that asks edit_post_meta for each field of the opened post; and the
  // enqueue_block_editor_assets call with the script's dependencies.
  WordPress.plugin({
    postTypes: [PostTypes.of(Task, {auth: {estimate: ManageOptions}})],
    editor: [Editor.metaPanel(Task, {title: "Task details"})]
  });
  ```
  `Editor.metaPanel(Task, {title: "Task details"})` adds a panel of the editor's Document settings to the posts of a post type class of the plugin, with one control per field of the class, in its order and labelled with its label: a text field for a `String`, a number field for an `Int`, which writes only a whole number from -2147483648 to 2147483647 and says so while its text is anything else, and a toggle for a `Bool`. `controls: {estimate: TaskControls.estimate, done: Hidden}` replaces a field's control with a component of the editor package that takes the field's `MetaControl<T>` (its `value`, its `label`, and `set`, which writes only a value of the field's type, so for an `Int` only a whole number in 32 bits), and leaves a `Hidden` field out of the panel (the control only: a save still sends the value the editor loaded, so `auth` is what keeps users from writing a field); a component of another type than its field, a key that is no field, a field listed twice, and every field hidden are compile errors (`WPHX7618`, `WPHX7967`, `WPHX7006`, `WPHX7619`). Each shows the post's value, or the field's default when the post stores none, and edits the post through core-data (`useEntityProp`), so an edit is an undo level and is saved with the post. It shows only the fields that the current user may write in that post (`edit_post_meta`, which the REST API asks too); the generated PHP tells the editor which those are in the editor settings (`block_editor_settings_all`, under the plugin's own key, with the post's ID), and a user who may write none gets no panel. A post type without fields or without `Editor` in its `supports` (WordPress opens its posts in the classic editor, which shows no panels), `Post` or `Page`, two panels for one type, a title that is not a literal, and a sidebar named as a panel's editor plugin (`<slug>-<class>-meta`, or `my-<slug>-<class>-meta` for a slug that starts with a digit, as no editor plugin name may) are compile errors. Checked in WordPress 7.0 by `scripts/scaffold/test-plugin-meta-panel.py` with SCRIPT_DEBUG on: an administrator edits each field of a new task, Undo and Redo step through the three edits, text that is no whole number in range is not written, the saved values reload and read back through the panel, `get_post_meta`, the stored rows and the REST API; each panel shows only in its own post type's editor, not in another type's or a core post's; a task whose stored estimate is outside the `Int` range saves a change of another field with 200 and keeps that value, and setting the estimate replaces it; an editor without `manage_options` sees no estimate, saves a change with 200 (the editor sends every meta value, and the plugin's REST filter leaves out an unchanged default that the user may not write), and gets no review panel at all, as its only field needs `manage_options`; each user's panel starts closed; in a chore panel with `controls`, the hidden field has no control and a save keeps its stored `true`, the plugin's own controls of the room and the effort edit, undo, redo and save their fields, the room's control keeps its own `useState` state while the panel renders again, one hour more than 2147483647 writes nothing, and an editor gets no effort control; no console error or warning, no `_doing_it_wrong()`, and axe finds no fault in the panels, whose controls the Tab key reaches in order. The same lane builds the task type without a panel with a wphx that has no browser SDK, as server code only, and that wphx refuses the panel plugin with `WPHX3500`: the panels are browser code, so they are opt-in. Limits: a control of your own gets its own field only, its `set` does not say why it wrote nothing, and a `set` kept for later, such as in a timer, can undo an edit made in between (`wordpresshx-g4.18`); `title` is required; the panel starts closed for each user, and no option opens it; a save stores a row for every field the user may write, also an untouched default, so a later change of a default does not reach those posts; which fields show is decided when the editor loads, so a change of capabilities shows after a reload; a stored value that the REST schema refuses, such as an `Int` outside 32 bits in a key adopted with `@:key`, shows the default and stays out of saves until the field is set, except after an Undo of the first panel edit, when a save still gets WordPress's 500 (`wordpresshx-g4.12`); no panel in the site editor or where the block editor is off (a type without `Editor`, the Classic Editor plugin, `use_block_editor_for_post_type`); a key without a leading `_` also shows in the Custom Fields box, whose save can replace a panel edit (`wordpresshx-g4.13`); meta of the plugin's own types only.
  `wphx build` compiles the entries into a second script, `editor/extensions.js`, separate from the blocks' script, and the generated PHP enqueues it on `enqueue_block_editor_assets` with the plugin's translations, except in the widgets editors, where WordPress refuses the `wp-editor` a sidebar needs. A view that is not `() -> ReactNode`, a member outside the editor package, a sidebar without a literal title, two sidebars with one name, and an invalid post type (a sidebar's post types are names in quotes, or `Post`, `Page` or a post type class of the plugin) are compile errors at the line that causes them (`packages/cli/scripts/test-project-api.py`, `packages/cli/scripts/test-editor-entry.py`). Checked by `scripts/examples/test-editor-examples.sh`, which builds [the editor sidebar](examples/editor-sidebar/README.md) and [the Todo data-store lab](examples/todo-data-store-lab/README.md) with `wphx build`, installs their ZIPs in WordPress 7.0, and uses their sidebars with Playwright (keyboard and mouse, the store's actions and subscription, axe, focus after closing, one load of the script, the title in German for a German-speaking user), and by `scripts/scaffold/test-plugin-dynamic-block.py` in the CI job, whose plugin has two blocks and two editor entries and loads only its block script in Appearance > Widgets with no `_doing_it_wrong()` call. Limits: `PluginSidebar`, with no icon, and the meta panels' `PluginDocumentSettingPanel` are the only editor SlotFills; body strings use `__` with the text domain written by hand; a block view that reads an editor entry's store finds it only where the editor extensions script loads, not in the widgets editors. [`packages/cli/README.md`](packages/cli/README.md#editor-entries-sidebars-stores-and-code-that-runs-when-the-editor-loads) describes the rest.
- **A classic theme from one declaration.** `WordPress.theme` declares a theme whose templates are server HXX. WordPress silently ignores a misspelt template file such as `singel.php`; here a template names its place in the hierarchy with a typed slot (`Index`, `Single`, `Page`, `Archive`, `FrontPage`, `Search`, `NotFound`), so there is no file name to misspell. Each template takes a record whose fields name the post values it reads, and the generated template reads exactly those with WordPress's own template tags, inside WordPress's own Loop. [Write a classic theme](#write-a-classic-theme) shows the same templates written by hand and in Haxe, and how to start a theme with `wphx new theme`.
  A list template may take a second record of the request's values, such as `pagination` (`get_the_posts_pagination()`), an archive's `archiveTitle` or a search's `searchQuery`, and a post's record may read `postClass`, and on `Single` and `Page` its `pageLinks` (`wp_link_pages()`) and `comments` (`comments_template()`, with a generated `comments.php`). The HTML of these template tags is one type, `TemplateTagHtml`, written as it is and made only by the generated reader, like `PostContent`. A misspelt field (`titel`), a field of another type (`content:String`), a field that another place reads (`pageLinks` in a list, `searchQuery` in an archive), a misspelt slot (`Singel`), a second template for one slot, a theme without `Index`, a list or front page template that takes one post, and swapped parameters are compile errors (the [`WPHX80xx` errors](packages/cli/README.md#wphx8001)), each with its fix, as are a menu location that no record reads, a logo or featured image without its theme support, and a hand-written template (`Templates.external`) whose file is missing, named in other letter case, outside the asset roots or not a `.php` file, or whose slot also has a generated template. The generated shell writes the doctype, `language_attributes()`, the charset and viewport, `wp_head()`, `body_class()`, `wp_body_open()`, a skip link, `<main id="content">` around each template, and `wp_footer()`. A title is escaped with `esc_html`, so `<em>` in a title shows as text, where `the_title()` prints it as HTML. A post's `link` or the site's `homeUrl` that a filter turns into a `javascript:` or `//host` URL becomes `href=""`; links inside core's HTML (`comments`, `pagination`, a menu, the logo) get `esc_url` only, as in a hand-written theme. Checked by `packages/cli/scripts/test-project-api.py` (the compile errors and the plan) and in WordPress 7.0 by `scripts/scaffold/test-theme.py`. That test compares the generated files with reviewed goldens and installs the ZIP with `Theme_Upgrader`. It checks that the hierarchy picks each of the seven files for the requests WordPress's documentation gives it (`front-page.php` for the front page with the latest posts and with a static page, `index.php` for the page of posts, `archive.php` for a category and an author), and that each page's HTML equals the hand-written twin's. It also covers the pagination, page links, post classes, comments, hostile links and a script title, and runs axe-core in Chromium on the front page and a post with its comment form at two widths with no finding, the skip link, no sideways overflow and the landmarks in order. It then replaces the theme with a build whose `single.php` is a hand-written file, checks that WordPress picks the copied file for every post and renders it as written while the other pages still equal the twin's, and runs the commands of [Write a classic theme](#write-a-classic-theme) and checks the new theme in the same site. Limits: no slots for `home.php`, `category.php` and the other specific files, which fall back to the slots above; `comments.php` writes core's comment list and form as they are; CSS is hand-written: no design tokens or generated CSS (`wordpresshx-sdk-084`); no widgets, custom header or background yet; no typed slots for a plugin's post types (`wordpresshx-5uw`); no theme hooks (`wordpresshx-c9v`); a hand-written template's output is not checked; `wphx dev` builds a theme but does not activate it. See [Classic themes](packages/cli/README.md#classic-themes-wordpresstheme).
- **An installable plugin ZIP.** `wphx build` writes `dist/<slug>.zip`, an ordinary WordPress plugin ZIP. A site owner uploads it through Plugins > Add New Plugin > Upload Plugin, and the server needs no Haxe, Node or build tools. The ZIP holds one `<slug>/` folder with only what the plugin needs at run time: the main plugin file, `uninstall.php` for a plugin with settings or an uninstall callback, `includes/`, the private runtime and, for blocks, `blocks/` and `editor/`. Build state, Haxe source, tests and source maps stay out. Two builds of the same source give the same bytes (two projects in `scripts/scaffold/test-plugin-production.py`, on one machine). The ZIP writer takes nothing from the machine: entries are stored, sorted, dated 1980-01-01 and marked `0644`. CI builds Recipe Cards on Linux and on macOS (x86_64) and requires every file of `build/` and `dist/`, the ZIP among them, to have the same bytes (`scripts/examples/test-cross-platform-build.py`). Only Recipe Cards is compared across platforms, and Windows builds are not compared. If a file that wphx does not own is already at that path, the build stops with `WPHX3306` and keeps the file. The plugin header carries `Update URI: false`, or the https address the declaration names with `updateUri`, so that, by WordPress.org's documented rule, a directory plugin with the same slug is not offered as an update that would replace it. Checked by `scripts/scaffold/test-plugin-rest.py`, which `scripts/scaffold/test-production.sh` runs. It installs the ZIP in WordPress 7.0 with `Plugin_Upgrader`, the way the upload screen does, once with PclZip and once with ZipArchive. It then activates the plugin, checks that WordPress's update check would send it to WordPress.org with `UpdateURI` `false`, calls its REST routes, deactivates and deletes it, and finds its files and routes gone. `scripts/scaffold/test-plugin-blocks.py` and `scripts/scaffold/test-plugin-markup.py` check that the ZIP of a plugin with a block, and of one with a markup package, holds exactly the published plugin files. CI also installs the ZIPs of Recipe Cards (`scripts/examples/test-first-vertical.py`) and of the two editor examples (`scripts/examples/test-editor-examples.py`) with `Plugin_Upgrader`. Limits: no SBOM, license texts or third-party notices, checksums or provenance yet (`wordpresshx-sdk-101`), no `readme.txt` for the WordPress.org directory, and installing over an older version is not tested. [`packages/cli/README.md`](packages/cli/README.md#installable-plugin-zip) lists what the ZIP contains and why.
- **reflaxe.php**, the Haxe-to-PHP compiler, admits a deliberately small typed subset of Haxe and rejects the rest with a compile error at the source position. Every fix is checked by differential tests that run the same program on the Haxe interpreter and as generated PHP and compare the output (`compiler/reflaxe.php/scripts/test.sh`). [`compiler/reflaxe.php/README.md`](compiler/reflaxe.php/README.md) lists what is admitted.

[Recipe Cards](examples/first-vertical/README.md) uses these plugin capabilities together, and `bash scripts/examples/test-first-vertical.sh` checks them in one site; its README lists each step of that check. Its recipe block, its `/card` route and its settings page intro read its settings class.

## Not yet

- `wphx dev` runs one WordPress site per project directory, and only one `wphx dev` at a time can run it. It has no command that deletes a kept site without starting a new one (`docker compose down --volumes` does it). It is untested with settings, the WordPress API and editor entries. Rebuilds and page reloads with the WordPress site running are tested only for scaffolded plugins; plugins with a block or a markup package, such as Recipe Cards, have their rebuilds tested without the site (`--services=none`).
- `wphx test` runs tests on the Haxe interpreter, not as PHP in WordPress. Tests cannot call the markup package or the editor package, a test class cannot be inside the markup package, and there is no assertion library: a test fails when it throws. `wordpresshx.api` has only a PHP backend, so a test that calls `Posts` or `SiteInfo` fails with `NotImplementedException`.
- No published `wphx` package: build it from a clone (see the [quick start](#quick-start)).
- Five hooks are reviewed by hand against every WordPress 7.0 caller. The other `CoreHooks` contracts are core's docblocks narrowed where core was seen or read to pass another type; a runtime recorder checked 635 of the 1,180 with typed arguments on one single-site install, and the rest are unverified. The contracts of other plugins' hooks come from the plugin's declaration. Where a contract is wrong, the adapter's run-time check skips the callback and reports the call, so the callback misses that call; on a hook that runs often this can flood a `WP_DEBUG_LOG` log until the plugin declares the hook itself. Core hook contracts take only `String`, `Int` and `Bool` arguments, so core filters whose value is an array, object or union, and the object arguments of many actions, have no contract yet (`wordpresshx-khj.1.31`), nor do hooks with dynamic names. A filter of another plugin declared with `Hook.declareAction` compiles, and its action adapter returns nothing, so every `apply_filters` on that hook returns null. A declared contract takes only `String`, `Int` and `Bool` arguments (no objects such as `WC_Product` or `WP_Post`), and its hook name only lowercase letters, digits and underscores (not `acf/save_post`). Plugin code cannot fire its own hooks with `do_action` or `apply_filters` yet.
- REST routes are all in one REST namespace per plugin. Handler parameters come only from the path's values, as `Int` or `String`, the query values, a write route's JSON body, and the plugin's own settings. A query value is a `String`, `Int`, `Bool` or enum abstract, not yet a list or a `Float` (WordPress splits a list value on commas and spaces; for a list, take one `String` such as `?ids=1,2` and split it), under the field's name exactly, with no renaming (write `final per_page:Int` for WordPress's usual `?per_page=20`), and WordPress's own conversion applies (`5.0` and `1e1` are integers, `TRUE` a boolean); `@:default` works on query fields only, and is a compile error on a body field. An answer holds no `Float`, maps, or optional or nullable values, and only a whole record may be null (a 404); a body holds no `Float` or maps, and only its own fields may be optional. A handler cannot tell a field sent as `null` from a field left out, so a `PATCH` cannot clear a value with `null`. A route whose handler takes `body` needs a JSON object in every request, at least `{}`, so `DELETE` options such as `force` belong in `query`. A type that contains itself, such as a tree of records, is refused; a route answers 200 for success, never 201, and the only error a handler can choose is that 404 (`wordpresshx-khj.1.42`); and there is no typed browser client for the routes (`wordpresshx-khj.2.1`).
- Plugin code can read posts and pages (`Posts.query`, `Posts.get`) and the site's name and tagline (`SiteInfo`) from WordPress. It reads the plugin's own post types, their post meta and their terms with `Posts.find`, `Posts.list` and `Terms.forPost` (one term and one meta equality filter, no other `WP_Query` argument), and a post's stored and rendered content with `Posts.storedContent` and `Posts.renderedContent`. It creates, changes, trashes and deletes posts of its own post types and WordPress's posts and pages (`Posts.create` and the others), without author, date, excerpt, featured image, categories or tags. It cannot write terms or options, or read users, comments, other plugins' post types or other options. Markup gets such data only through a loader: one per block or intro, with no block context (the current post) and no caching, whose result cannot hold a link (`ValidatedUrl`), rich HTML other than a post's rendered content (`KsesHtml`), nested records or lists inside a record yet. A settings page intro's loader is not checked in WordPress. `Posts.get` and `Posts.query` give a post's id, type, status, title, slug and link only (no excerpt, dates or author), with no offset or order options; `Posts.find` and `Posts.list` add the date for the plugin's own types, and order by date, title or menu order.
- A dynamic block's attributes and context values must be `String`, `Int` or `Bool`; enum attributes have no defined stored value yet (`wordpresshx-khj.1.27`). The render function gets no `WP_Block`, a context name cannot be namespaced (`acme/tone`, `wordpresshx-g5.4`), and a loader gets no block context (`wordpresshx-g5.3`). A template gives no attributes to WordPress's blocks, and the edit view cannot narrow `allowedBlocks` by an attribute. A block has at most one stylesheet, no editor-only or view-only stylesheet, and its view script is a classic script, not a script module (Interactivity, `wordpresshx-sdk-067`); all view script functions of a plugin share one script. The server-rendered preview (`ServerPreview`) shows the edited post's context, not that of a Query Loop item, and no inner blocks. A static block's save view that does not spread `BlockProps.save` on its root element loses the editor's block supports, such as colors and spacing, and no compile check catches that yet (`wordpresshx-dzc`); neither does one for an edit view whose block element spreads `InnerBlocksProps.edit(props, {className: ...})` without `BlockProps.edit`, which leaves a block that the editor cannot select or style. Editor code may use only the reviewed list of WordPress 7.0 editor components (seven, and `ServerSideRender` through `ServerPreview`) and script handles (ten). Editor stores are checked for their type, not their key. Editor entries offer one SlotFill, the sidebar, and no editor stylesheet.
- Settings: text fields and checkboxes only, on pages under the Settings menu, with no description, sections, custom slug, menu title or capability. Only hook callbacks, route handlers, render functions and intros read them (not helper code or static initializers), and Haxe code cannot write them. No admin pages whose whole body is server HXX, and no top-level admin menus.
- The editor package's `tr` and `trn` write no `translators:` comment yet: that needs Genes' typed leading comment, under review upstream (`wordpresshx-khj.1.70`). A static block's save view may not call `tr`, directly or through a static field it reads, but `tr` in a function a save view calls is not refused. No translations are bundled in the plugin's ZIP (`wordpresshx-khj.1.59`), and `wphx` writes no `.pot` file (`wordpresshx-khj.1.53`). The `make-pot` check skips `block.json`'s title and description (`wordpresshx-khj.1.67`), and `tr` reachable from a hook that fires before `after_setup_theme` is not refused (`wordpresshx-khj.1.61`). No versioned upgrade routines for a plugin's stored data (`wordpresshx-khj.1.55`), and deleting a plugin removes only the options of its settings unless its `onUninstall` callback removes more. No typed API for options, cron events or roles in lifecycle callbacks (`wordpresshx-khj.1.56`), no must-use plugins, and a project macro that tampers with the build plan to swap the activation and deactivation callbacks, or to flip `keepDataOnUninstall`, is not caught. The site owner cannot choose to keep the plugin's data when deleting it (`wordpresshx-khj.1.57`).
- Themes are classic themes with seven hierarchy slots, menus and a custom logo; a hand-written PHP template (`Templates.external`) is checked only with `php -l`, and `wphx dev` does not activate a theme. There are no block themes or `theme.json` (`wordpresshx-sdk-084`), and no complete sites: the site producer is not built yet.
- WordPress 7.0 is the only WordPress version tested. Recipe Cards and the plugin lanes run on PHP 8.4. On PHP 7.4, which generated headers declare as the minimum, only Recipe Cards runs in WordPress (its hooks, routes, settings page, blocks and removal, not the editor); other generated PHP is checked there outside WordPress. PHP 8.0 to 8.3 are not tested. MySQL 8.4 appears only in narrower checks. CI does not run a PHP built without mbstring; the lane that checks a site without it disables one mbstring function. The PHP error-handling checks run WordPress through the PHP command line, not a web server. CI runs `wphx` on Ubuntu 24.04. On macOS 15, CI only builds `wphx` and Recipe Cards and compares the bytes with the Linux build; `wphx dev`, `wphx test` and WordPress are not run there. On Windows only its process cleanup is tested.
- The plugin ZIP has no SBOM, license texts or checksums yet (`wordpresshx-sdk-101`), and no `readme.txt` for the WordPress.org directory. Installing a new version over an old one is not tested, and no updater is generated.
- No release.

## Direction

This is the goal, not a current capability (epic `wordpresshx-khj`): a developer or an AI agent builds, checks and ships ordinary WordPress plugins, blocks, themes and complete sites using only typed Haxe and HXX, verified in real WordPress. Compile errors and machine-readable diagnostics should point at the source line, so that people and agents can fix a mistake before WordPress runs. [Why WordPressHx](docs/why-wordpresshx.md#6-direction) lists the planned work by task, including shorter declarations and typed WordPress API bindings (`wordpresshx-khj.1`).

The intended build flow:

```text
Haxe declarations and source
          |
          v
validated semantic build plan
          |
          +--> native PHP and templates
          +--> strict TS/TSX/JS and assets
          +--> WordPress metadata and packages
          |
          v
unmodified vanilla WordPress and Gutenberg
```

The product is not a WordPress fork, a replacement runtime, a generic CMS abstraction, or a proprietary site builder. WordPressHx and the separate `wordpress-hx` port, a different project that ports WordPress Core itself to Haxe, may share released generic compiler packages and public contracts, but neither project may import the other's unpublished implementation internals or merge its compatibility claims. The longer-term architecture should compose with the maintainer's broader Haxe compiler and framework family through portable Haxe contracts, versioned schemas and immutable compiler packages, without floating dependencies on sibling repositories.

## Architecture decisions

- [ADR-006](docs/adr/006-semantic-plan-and-emitter-contract.md): the versioned semantic build plan and staged emitters behind the flow above. Its contract fixtures pass in CI (`scripts/semantic-plan/test.sh`, `scripts/semantic-collector/test.sh`).
- [ADR-007](docs/adr/007-generated-artifact-ownership.md): generated-file ownership. `wphx build` publishes a complete staged tree with a path-and-hash manifest written last and recovers from an interrupted publish; `wphx clean` removes only files whose bytes still match. Checked by `scripts/ownership/test.sh`.
- [ADR-016](docs/adr/016-project-and-cli-configuration.md): the project-local `wphx` command, its exact project lock, and the `wphx dev` loop: watched rebuilds that keep the last good build live when one fails, a managed Haxe compile server, development services and WordPress reload. `scripts/dev-loop/test-production.sh` checks the loop; `.github/workflows/windows-dev-loop.yml` checks only service process cleanup on Windows.

## Plans and checks

The current plan lives in the repository's Beads database. The project goal is the epic `wordpresshx-khj`; M1 is `wordpresshx-sdk-plan.5`:

```bash
bd ready
bd show wordpresshx-khj
```

The original product requirements, with the exact-profile MVP, feasibility gates, risk register and evidence contract, are in [docs/product/wordpress-hx-sdk-product-requirements.md](docs/product/wordpress-hx-sdk-product-requirements.md).

[`.github/workflows/repository.yml`](.github/workflows/repository.yml) decides what CI runs. The main checks, from the repository root:

```bash
bash scripts/examples/test-first-vertical.sh             # M1: Recipe Cards in WordPress 7.0 and the block editor
bash scripts/examples/test-quick-start.sh                # the quick start above, through wphx dev
bash scripts/scaffold/test-production.sh                 # wphx new/build/check/dev: hooks, routes, blocks, settings, markup
bash compiler/reflaxe.php/scripts/test-semantic-matrix.sh  # Haxe-to-PHP semantics: Haxe interpreter versus generated PHP
bash scripts/check-repository.sh                         # repository checks that the pre-commit hook also runs
```

[docs/testing-strategy.md](docs/testing-strategy.md) describes the test layers.

## Local safety hooks

Install and verify the tracked hooks in every clone or worktree:

```bash
bash scripts/hooks/install.sh
bash scripts/hooks/test.sh
```

They pin Haxe Formatter 1.18.0 and Gitleaks 8.30.0, format staged Haxe, reject machine-local paths, scan staged changes, and scan complete reachable history before push. Synchronize Beads through `bash scripts/beads/push-safe.sh` so decoded issue state and history are scanned before the separate Dolt ref is published.

## Compiler direction

- PHP: continue the custom Reflaxe PHP compiler originating in `wordpresshx-port` as an independently structured generic package under `compiler/reflaxe.php` in this monorepo during 0.x. The SDK must not import the port's Core linker, original-path replacement machinery, or internal source paths. [ADR-004](docs/adr/004-generic-php-compiler-home.md) defines the boundary and later extraction triggers.
- Browser: use the sibling genes-ts project as the compiler authority. Any required change must be generalized in an isolated upstream worktree, protected by a non-WordPress regression fixture and the relevant full upstream suite, and submitted upstream before this repository pins it.

The browser-compiler selection baseline is the immutable genes-ts `v1.33.0`
release. SDK-031 preserves the historical `v1.36.3` strict-fixture evidence
and G2.5 the `v1.38.0` typed-linked-carrier adoption. Every Genes build in this
repository, the wphx CLI and the Gutenberg/browser package alike, now uses one
pin: the `compiler` entry of
[`packages/gutenberg/dependency-lock.json`](packages/gutenberg/dependency-lock.json).
The [browser compiler pin](docs/architecture/browser-compiler.md) explains how
it is checked and how to move it. These are compiler-input and bounded fixture
claims, not yet a complete WordPress browser support claim.

SDK-032 now layers typed Haxe inline markup over that boundary for the exact
`wp70-release` React/Gutenberg profile. Its Haxe-only registration-proof page
exercises Button, Notice, hooks, state, context, DOM refs, mouse and keyboard
events, fragments, conditions, loops, and closed spreads, then verifies the
generated TSX, real React runtime, accessibility structure, visual bundle, and
source maps. SDK-033 adds exact dependency/asset/translation output, SDK-034
adds a real-Chromium browser trace CLI with exact esbuild composition and an
authenticated two-stage fallback, and SDK-035 proves the bounded strict/classic
Genes differential. Source correlation through the final official
`@wordpress/scripts` entry also passes; remaining G2 follow-ups stay separately
tracked, so G2 is not yet closed.

See [CONTRIBUTING.md](CONTRIBUTING.md) for the working agreement and [docs/](docs/) for the documentation map.

## Policies

- [Governance](GOVERNANCE.md)
- [Security](SECURITY.md)
- [Support](SUPPORT.md)
- [Contribution workflow](CONTRIBUTING.md)
- [Provisional licensing review packet](LICENSES/README.md)
- [Release status](docs/release/README.md)

No repository-wide license or public distribution grant exists. ADR-020 now has
a provenance-bound provisional GPL-2.0-or-later recommendation, generated-output
origin model, component inventory, and recorded publication blocker; it
remains proposed pending a named qualified reviewer, product-owner approval, and
SDK-002 artifact/notice proof. Run `python3 scripts/licenses/test-license-policy.py`
to verify that the license inventory matches the lock files.
