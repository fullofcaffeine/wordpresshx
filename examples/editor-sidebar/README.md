# Typed Gutenberg editor sidebar

A small WordPress plugin, written only in Haxe and HXX, that adds a "Todo
Studio readiness" sidebar to the block editor for posts. An entry in the
editor's Options menu opens it, a toggle turns "Require editorial review" on
or off, and a button cycles the publishing pace through CALM, FOCUSED and
URGENT. Pages do not get the sidebar. `wphx build` builds it into an ordinary
WordPress plugin ZIP with no hand-written JavaScript, PHP or JSON.

It answers one practical question: **can a Haxe component take part in the
real Gutenberg editor without recreating Gutenberg?** WordPress keeps owning
the plugin registry, the editor store, the SlotFill menus, the components and
focus handling.

**QA tier: Tier B, capability showcase.** The check below builds the plugin
with `wphx build`, installs its ZIP in WordPress 7.0 through WordPress's
upload installer, and uses the sidebar in Chromium.

This is not the Todo Studio application. The controls keep local React state
and save nothing. For shared state through WordPress's own data registry, see
the [Todo data-store lab](../todo-data-store-lab/README.md).

## The source

- [`src/todo/readiness/Site.hx`](src/todo/readiness/Site.hx) declares the
  plugin, slug `todo-readiness`, and its one sidebar:

  ```haxe
  WordPress.plugin({
      name: "Todo Studio Readiness",
      description: "A publishing-readiness sidebar for the block editor, written in Haxe.",
      editor: [
          Editor.sidebar(Runway.render, {title: "Todo Studio readiness", postTypes: ["post"]})
      ]
  });
  ```

- [`src/todo/readiness/editor/Runway.hx`](src/todo/readiness/editor/Runway.hx)
  is the sidebar's content, returned as HXX: the toggle, the pace and its
  button.
- [`src/todo/readiness/editor/EditorStyles.hx`](src/todo/readiness/editor/EditorStyles.hx)
  is the sidebar's CSS, rendered in a `<style>` element.
- [`src/todo/readiness/editor/import.hx`](src/todo/readiness/editor/import.hx)
  holds the imports of every module in the editor package: the components,
  the React types and `useState`, and `tr` (see
  [Project layout](../../packages/cli/README.md#project-layout)).

`Editor.sidebar` adds what the earlier, hand-wired version of this example
wrote itself: the editor plugin name and the sidebar name (both
`todo-readiness-runway`, from the plugin slug and the view's class), the
Options-menu entry, the title in both places, translated with `__` and the
plugin slug as the text domain, and the rule that only posts show it.
`Runway`'s texts go through `tr` (`wordpresshx.I18n`), which writes
`@wordpress/i18n`'s `__` with the plugin slug.

From source to editor:

~~~text
Site.hx + editor/Runway.hx
  -> Genes emits strict TSX for the editor extensions script
  -> the official WordPress build externalizes the Gutenberg packages
  -> generated PHP enqueues editor/extensions.js on enqueue_block_editor_assets,
     with its translations, except in the widgets editors
  -> Gutenberg owns rendering, focus, and SlotFill behavior
~~~

A sidebar without a title, a title that is not a literal, a view that is not a
public static function `() -> ReactNode` of the editor package, a post type
name with a capital letter, and a Gutenberg component that no catalog admits
stop the build at the Haxe line, before WordPress runs.
[`packages/cli/README.md`](../../packages/cli/README.md#editor-entries-sidebars-stores-and-code-that-runs-when-the-editor-loads)
lists them.

## Build and check it

You need Docker with Compose v2, Haxe 4.3.7 through Lix 15.12.4, Node 22.17.0
with npm 10.9.2, PHP, Python 3 and Git. From the repository root:

~~~sh
bash scripts/examples/test-editor-examples.sh
~~~

Expect the last line `editor examples WordPress check passed`. CI runs the
same command in the `haxe (examples)` job. It builds `wphx`
first, then checks this example and the
[Todo data-store lab](../todo-data-store-lab/README.md); the part after the
`wphx` build took about a minute and a half locally on macOS.
[`scripts/examples/test-editor-examples.py`](../../scripts/examples/test-editor-examples.py)
lists every check. For this example it:

1. builds two copies with `wphx build` and requires byte-identical ZIPs; the
   plugin folder must hold exactly the main file, `includes/` (the loader,
   the generated adapter and its hook registration) and
   `editor/extensions.js` with `editor/extensions.asset.php`; the script must
   depend on exactly `react-jsx-runtime`, `wp-components`, `wp-data`,
   `wp-editor`, `wp-element`, `wp-i18n` and `wp-plugins`; and the adapter
   must be the reviewed
   [`expected/todo-readiness-PrivateBridge.php`](../../scripts/examples/expected/todo-readiness-PrivateBridge.php);
2. starts WordPress 7.0 with MySQL, installs the ZIP through `Plugin_Upgrader`
   as the upload screen does, and activates it;
3. calls the adapter as WordPress does on `enqueue_block_editor_assets` and
   finds the script enqueued once, at the plugin's `editor/extensions.js`, in
   the footer, with the slug as its text domain; with `wp-edit-widgets`
   enqueued first, as in the widgets editor, it finds nothing enqueued;
4. in Chromium (`scripts/examples/editor-sidebar-playwright.mjs`): opens a
   draft post, finds the script loaded once, opens the Options menu and its
   "Todo Studio readiness" entry with the keyboard, and sees the sidebar with
   "TODOSTUDIO / EDITOR CHECK"; tabs into it; turns "Require editorial review"
   on with Space and off with a click; sees the pace change from CALM to
   FOCUSED after "Change pace"; reaches both controls with Tab, each with a
   visible focus; finds nothing with axe in the sidebar (WCAG 2.2 A and AA,
   see `docs/testing-strategy.md`); closes the sidebar with its toolbar button
   and finds the focus back on that button; removes the sidebar with
   `wp.plugins.unregisterPlugin`; opens a draft page and finds no "Todo Studio
   readiness" entry; logs in as an administrator whose language is German and
   finds the entry as "Todo-Studio-Bereitschaft" and the panel in German
   ("Bevor das live geht", "Redaktionelle Prüfung verlangen"), with the
   `<b>` and `&` of the "Change pace" translation shown as text; and sees no
   console or page errors. The translation file is WP-CLI's: `make-pot` on
   the built plugin must find exactly the title and `Runway`'s texts, and the
   hand-written `scripts/examples/todo-readiness-de_DE.po` becomes the
   script's JSON file through `update-po` and `make-json`, put where
   WordPress looks for a language pack's;
5. deactivates and deletes the plugin as the Plugins screen does.

Every expected value in those scripts is written by hand. The WordPress site
is removed when the script ends.

To build the plugin yourself, build `wphx` (`npm --prefix packages/cli run
build`) and run `node ../../packages/cli/build/wphx.js build` in this
folder; the ZIP is `dist/todo-readiness.zip`.

To leave a local site running so you can click through the sidebar:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh editor-sidebar
~~~

It builds the plugin with `wphx build` first if `build/wordpress` has none,
and prints the editor URL and the local test login. Stop the site and remove
its database with:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh editor-sidebar stop
~~~

## Not covered

- Nothing is saved: the toggle and the pace reset when the editor reloads.
- The sidebar has no icon option. A panel in the document settings exists only
  for post meta (`Editor.metaPanel`), and a pre-publish panel is not available
  yet.
- The plugin ships no translation files, and its texts have no
  `translators:` comment yet (they need Genes' typed leading comment,
  `wordpresshx-khj.1.70`).
- No test covers the site editor.
- One WordPress version (7.0), one database (MySQL), and Chromium only.
