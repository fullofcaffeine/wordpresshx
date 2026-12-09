# Typed Gutenberg editor sidebar

A small WordPress editor extension written only in Haxe and HXX. It adds a
"Todo Studio readiness" sidebar to the block editor for posts: an entry in the
editor's Options menu opens it, a toggle turns "Require editorial review" on
or off, and a button cycles the publishing pace through CALM, FOCUSED and
URGENT. Pages do not get the sidebar. The plugin registration, the post-type
rule, the state, the Gutenberg controls and the markup are Haxe; the build
produces an ordinary WordPress plugin with no hand-written JavaScript and no
browser HXX parser.

It answers one practical question: **can a Haxe component take part in the
real Gutenberg editor without recreating Gutenberg?** WordPress keeps owning
the plugin registry, the editor store, the SlotFill menus, the components and
focus handling.

**QA tier: Tier B, capability showcase.** The check below builds the plugin,
installs and activates it in WordPress 7.0, and uses the sidebar in Chromium.
A package test script builds it, not `wphx build`; see
[Why not `wphx build` yet](#why-not-wphx-build-yet).

This is not the Todo Studio application. The controls keep local React state
and save nothing. For shared state through WordPress's own data registry, see
the [Todo data-store lab](../todo-data-store-lab/README.md).

## The source

- [`src/todo/readiness/Main.hx`](src/todo/readiness/Main.hx): the whole
  extension. `main` registers the plugin with `EditorPlugins.register`;
  `render` shows the sidebar only when `CurrentPost.isType` matches `post`;
  `ReadinessSidebar` returns the Options menu entry and the sidebar as HXX.
- [`src/todo/readiness/EditorStyles.hx`](src/todo/readiness/EditorStyles.hx):
  the sidebar's CSS, rendered in a `<style>` element inside the sidebar.

The flow from source to editor:

~~~text
typed Haxe identities + inline HXX
  -> Genes emits strict TSX
  -> the official WordPress build externalizes Gutenberg packages
  -> generated PHP registers and enqueues the editor script
  -> Gutenberg owns rendering, focus, and SlotFill behavior
~~~

`PluginName.literal`, `SidebarName.literal` and `PostTypeName.literal` reject
an invalid name at its Haxe source line. Component props and event handlers
are checked before any TSX exists. If you write an invalid plugin name, leave
out the sidebar's required title, use a Gutenberg component that is not
public, or pass a sidebar name where a plugin name belongs, the build stops
before WordPress starts and points at the Haxe line; step 3 of the check
below tries each of these.

## Build and check it

You need Docker with Compose v2, Haxe 4.3.7 through Lix 15.12.4, Node 22.17.0
with npm 10.9.2, Python 3 and Git. From the repository root:

~~~sh
bash packages/gutenberg/scripts/test-editor-plugin.sh
~~~

Expect the last line `SDK-063 typed Gutenberg editor plugin gate passed`. CI
runs the same command in the `wordpress-runtime` job on every pull request
that changes more than documentation. The CI step takes about a minute; it
took about 7 minutes locally on macOS.

The script compiles this folder's `src/` through
[`packages/gutenberg/profiles/editor-plugin-strict.hxml`](../../packages/gutenberg/profiles/editor-plugin-strict.hxml).
In order, it:

1. checks the Haxe formatting of `src/` and rejects `Dynamic`, `Any`, `cast`,
   `Reflect` and `untyped` in it;
2. compiles `src/` twice with Genes and requires identical output;
3. checks that four broken programs in
   `packages/gutenberg/test-negative-editor/` fail to compile for the expected
   reason: an invalid plugin name (`WPX6301`), a sidebar without a title
   (`WPX3216`), a component that is not public (`WPX3207`), and a sidebar name
   passed as a plugin name;
4. type-checks the generated TSX with strict TypeScript, with no `any` or
   `unknown`, and bundles it twice with the pinned `@wordpress/scripts`
   (`packages/gutenberg/scripts/verify-editor.mjs`); the bundle imports
   exactly `@wordpress/components`, `data`, `editor`, `element`, `i18n` and
   `plugins`, and has exactly the nine translatable strings listed in that
   file;
5. generates the plugin twice and compares the two folders
   (`packages/gutenberg/scripts/emit-editor-plugin.py`), then checks its PHP
   syntax on PHP 7.4 and 8.4; the plugin's main file registers
   `build/editor.js` on `enqueue_block_editor_assets`, with its translations;
6. starts WordPress 7.0 with MySQL, copies the plugin folder into
   `wp-content/plugins/`, activates it, and creates a draft post and a draft
   page (`packages/gutenberg/scripts/run-wordpress-editor-lane.sh`);
7. in Chromium (`packages/gutenberg/scripts/run-editor-playwright.mjs`):
   opens the post, opens the Options menu and its "Todo Studio readiness"
   entry with the keyboard, and sees the sidebar with "TODOSTUDIO / EDITOR
   CHECK"; tabs into it; turns "Require editorial review" on with Space and
   off with a click; sees the pace change from CALM to FOCUSED after "Cycle
   publishing priority"; finds no serious or critical axe (WCAG 2 A and AA)
   problems; closes the sidebar with its toolbar button and finds the focus
   back on that button; removes the plugin with
   `wp.plugins.unregisterPlugin`; opens the page and finds no "Todo Studio
   readiness" entry; and sees no console or page errors.

Every expected value in those scripts is written by hand. The WordPress site
is removed when the script ends.

A faster check, without WordPress or Chromium (steps 1 to 5 only):

~~~sh
bash packages/gutenberg/scripts/test-editor-plugin.sh --skip-wordpress
~~~

To keep the generated plugin and the editor screenshot, set
`SDK063_VISUAL_OUTPUT=packages/gutenberg/sdk063-preview` on either command.
The plugin is written to `packages/gutenberg/sdk063-preview/wordpress-plugin/`
(slug `wordpresshx-sdk063-editor`); Git ignores that directory.

To leave a local site running so you can click through the sidebar:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh editor-sidebar
~~~

It prints the editor URL and the local test login, and builds the plugin first
if `sdk063-preview` has none. Stop the site and remove its database with:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh editor-sidebar stop
~~~

## Why not `wphx build` yet

This folder is not a `wphx` project yet, because `wphx build` cannot build an
editor sidebar today. Its editor build (`PluginEditorBuild` in `packages/cli`)
builds only the blocks that `WordPress.plugin` declares:

- it runs only when `WordPress.plugin` declares a block, and its packaged entry
  registers only blocks, so a sidebar or a store has no place in it (an
  editor package without a block gets the warning `WPHX3507`);
- it publishes the bundle only as the blocks' editor script, and cannot
  enqueue a plugin-wide editor script on `enqueue_block_editor_assets`.

The editor compile already types every component this example uses
(`<PluginSidebar>`, `<PluginSidebarMoreMenuItem>`, `<PanelBody>`,
`<ToggleControl>`) and admits the script handles it needs (`wp-data`,
`wp-plugins`, `wp-editor`, `wp-i18n`); see "Components and script handles"
in [the CLI README](../../packages/cli/README.md#components-and-script-handles).

When `wphx` can do these things, this folder becomes a `wphx new plugin`
project like [Recipe Cards](../first-vertical/README.md), built with `wphx
build` and installed from its ZIP.

## Not covered

- `wphx build` does not build it, and the check does not install it from a ZIP
  through WordPress's upload installer; it copies the plugin folder.
- The plugin's slug, text domain and script handle still carry the old
  milestone name (`wordpresshx-sdk063-...`).
- Nothing is saved: the toggle and the pace reset when the editor reloads.
- One WordPress version (7.0), one database (MySQL), and Chromium only.
