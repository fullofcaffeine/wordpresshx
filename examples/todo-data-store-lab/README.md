# Todo data-store lab

A block editor sidebar, written only in Haxe and HXX, whose state lives in a
typed store inside WordPress's own `@wordpress/data` registry. The sidebar
shows three fixed tasks that you can complete and reopen, a "Require editorial
review" toggle, a run priority (calm, focused, urgent), and a "Rehearse sync"
button. The first rehearsal waits briefly and fails on purpose; "Retry sync"
then succeeds. Every click sends a typed action through a pure Haxe reducer,
and WordPress's registry stores the result, notifies subscribers and redraws
the sidebar.

The useful difference from plain JavaScript shows before the browser runs: the
store key, the state, the reducer, the action type and its `type` field, the
dispatched actions and the selectors form one contract that the Haxe compiler
checks. If they disagree, the compiler reports the source line. There is no
string-typed action bag and no `any`.

**QA tier: Tier B, capability showcase.** The check below runs the store's
unit test, builds the plugin, installs and activates it in WordPress 7.0, and
uses the sidebar in Chromium, including the failed and retried sync. A package
test script builds it, not `wphx build`; see
[Why not `wphx build` yet](#why-not-wphx-build-yet).

This is a foundation for Todo Studio, not the application itself. The state
is in memory: nothing is saved to WordPress, and it resets when the editor
reloads.

## The source

- [`src/todo/lab/TodoDomain.hx`](src/todo/lab/TodoDomain.hx): the immutable
  state, the closed set of action types, the action constructors, the pure
  reducer and the `remaining` selector.
- [`src/todo/lab/TodoStore.hx`](src/todo/lab/TodoStore.hx): defines and
  registers the store, subscribes to it, and gives the UI command names
  (`toggleTask`, `toggleReview`, `rehearseSync`).
- [`src/todo/lab/Main.hx`](src/todo/lab/Main.hx): registers the store and the
  editor plugin, and returns the sidebar as HXX; it shows only on posts.
- [`src/todo/lab/DataStoreStyles.hx`](src/todo/lab/DataStoreStyles.hx): the
  sidebar's CSS.
- [`test/todo/lab/TodoDomainTest.hx`](test/todo/lab/TodoDomainTest.hx): a unit
  test of the reducer and the selector, with hand-written expected values.
- [`DataStore.hx`](../../packages/gutenberg/src/wordpress/hx/gutenberg/data/DataStore.hx),
  in the SDK, is the reusable entry point that checks a store definition at
  compile time.

The store definition is small:

~~~haxe
private static final key = StoreKey.literal("wordpresshx/todo-studio-lab");
private static final store:TypedDataStore<TodoState, TodoAction> = DataStore.define(key, TodoDomain.initial(), TodoDomain.reduce);
~~~

`DataStore.define` checks that the reducer takes the declared state and the
closed action type, returns the same state type, and that the action has a
string-compatible `type` field. `StoreKey.literal` checks the namespaced key.
The operations stay typed:

~~~haxe
DataStores.register(store);
final current:TodoState = DataStores.snapshot(store);
DataStores.send(store, TodoDomain.toggleTask("invite-review"));
~~~

`send` takes only this store's action type, so passing a string does not
produce a late Redux error: Haxe rejects the program. Step 4 of the check
below tries this.

## Build and check it

You need Docker with Compose v2, Haxe 4.3.7 through Lix 15.12.4, Node 22.17.0
with npm 10.9.2, Python 3 and Git. From the repository root:

~~~sh
bash packages/gutenberg/scripts/test-data-store.sh
~~~

Expect the last line `SDK-064 typed WordPress data-store gate passed`. CI runs
the same command in the `wordpress-runtime` job on every pull request that
changes more than documentation. The CI step takes about a minute; it took
about 9 minutes locally on macOS.

The script compiles this folder's `src/` through
[`packages/gutenberg/profiles/data-store-strict.hxml`](../../packages/gutenberg/profiles/data-store-strict.hxml)
and the unit test through
[`data-store-unit.hxml`](../../packages/gutenberg/profiles/data-store-unit.hxml).
In order, it:

1. checks that the pinned WordPress 7.0 `@wordpress/data` source and npm
   package match the profile;
2. checks the Haxe formatting of `src/` and `test/` and rejects `Dynamic`,
   `Any`, `cast`, `Reflect` and `untyped` in them;
3. compiles `src/` twice with Genes and the unit test twice, requires
   identical output, and runs the unit test twice: completing a task leaves
   one remaining and keeps the old state unchanged; review, priority,
   loading, the failed sync and the recovered sync each give the expected
   state;
4. checks that four broken programs in
   `packages/gutenberg/test-negative-data-store/` fail to compile for the
   expected reason: an invalid store key (`WPX6401`), an action without a
   `type` field (`WPX6405`), a reducer that returns another state type
   (`WPX6403`), and a string sent as an action;
5. type-checks the generated TSX with strict TypeScript, with no `any` or
   `unknown`, and bundles it twice with the pinned `@wordpress/scripts`
   (`packages/gutenberg/scripts/verify-data-store.mjs`);
6. generates the plugin twice and compares the two folders
   (`packages/gutenberg/scripts/emit-data-store-plugin.py`), then checks its
   PHP syntax on PHP 7.4 and 8.4;
7. starts WordPress 7.0 with MySQL, copies the plugin folder into
   `wp-content/plugins/`, activates it, and creates a draft post and a draft
   page (`packages/gutenberg/scripts/run-wordpress-data-store-lane.sh`);
8. in Chromium (`packages/gutenberg/scripts/run-data-store-playwright.mjs`):
   opens the post and the "Todo data-store lab" entry of the Options menu
   with the keyboard; sees "2" tasks remaining and `REV 0`, `SUB 0` in the
   footer; completes "Invite an editorial review" with the keyboard and sees
   "1" and a "Reopen" button; turns on "Require editorial review"; changes
   the priority from calm to focused; clicks "Rehearse sync" and sees the
   button disabled while loading, then "Offline rehearsal: no task data was
   lost."; clicks "Retry sync" and sees it disabled again, then "Preview
   synchronized through the native registry."; reads `REV 7` and at least
   7 subscription calls in the footer; finds no serious or critical axe
   problems; closes the sidebar and finds the focus back on its toolbar
   button; opens the page and finds no "Todo data-store lab" entry; removes
   the plugin with `wp.plugins.unregisterPlugin`; and sees no console or page
   errors.

Every expected value in those scripts is written by hand. The WordPress site
is removed when the script ends.

A faster check, without WordPress or Chromium (steps 1 to 6 only):

~~~sh
bash packages/gutenberg/scripts/test-data-store.sh --skip-wordpress
~~~

To keep the generated plugin, its asset plan, the screenshot and the browser
evidence, set `SDK064_VISUAL_OUTPUT=packages/gutenberg/sdk064-preview` on
either command. Git ignores that directory.

To leave a local site running so you can click through the sidebar:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh todo-data-store-lab
~~~

It prints the post editor URL and the local test login, and builds the plugin
first if `sdk064-preview` has none. Open the editor's Options menu and choose
**Todo data-store lab**. Stop the site and remove its database with:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh todo-data-store-lab stop
~~~

## Try a safe change

Add a new value to `TodoActionType`, an action constructor, and a matching
reducer branch in `TodoDomain.hx`. Then add an assertion to
`TodoDomainTest.hx` and an HXX control in `Main.hx`. If you forget a type or
send the wrong action, the compiler stops at the mistake before the WordPress
build begins.

## Why not `wphx build` yet

This folder is not a `wphx` project yet, because `wphx build` cannot build it
today. Its editor build (`PluginEditorBuild` in `packages/cli`) builds only the
blocks that `WordPress.plugin` declares:

- it types the block views with the block component catalog only, so the
  sidebar's `<PluginSidebar>`, `<PluginSidebarMoreMenuItem>`, `<PanelBody>`
  and `<ToggleControl>` fail with `WPX3207`;
- it runs only when `WordPress.plugin` declares a block, and its packaged entry
  registers only blocks, so a sidebar or a store has no place in it (an
  editor package without a block gets the warning `WPHX3507`);
- it admits only the script handles that blocks use, so the store alone fails
  with `WPHX3504` for `wp-data`, even next to a block; the sidebar also needs
  `wp-plugins`, `wp-editor` and `wp-i18n`;
- it publishes the bundle only as the blocks' editor script, and cannot
  enqueue a plugin-wide editor script on `enqueue_block_editor_assets`.

When `wphx` can do these things, this folder becomes a `wphx new plugin`
project like [Recipe Cards](../first-vertical/README.md), built with `wphx
build` and installed from its ZIP.

## Not covered

- `wphx build` does not build it, and the check does not install it from a ZIP
  through WordPress's upload installer; it copies the plugin folder.
- You cannot add or delete tasks; the three tasks are fixed in
  `TodoDomain.initial()`. Nothing is saved to WordPress, and there is no REST
  route.
- The sync is a rehearsal: a timer, not a network request.
- The plugin's slug, text domain and script handle still carry the old
  milestone name (`wordpresshx-sdk064-...`).
- One WordPress version (7.0), one database (MySQL), and Chromium only.
