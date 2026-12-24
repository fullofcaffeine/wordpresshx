# Todo data-store lab

A WordPress plugin, written only in Haxe and HXX, whose block editor sidebar
keeps its state in a typed store inside WordPress's own `@wordpress/data`
registry. The sidebar shows three fixed tasks that you can complete and
reopen, a "Require editorial review" toggle, a run priority (calm, focused,
urgent), and a "Rehearse sync" button. The first rehearsal waits briefly and
fails on purpose; "Retry sync" then succeeds. Every click sends a typed action
through a pure Haxe reducer, and WordPress's registry stores the result,
notifies subscribers and redraws the sidebar. `wphx build` builds it into an
ordinary WordPress plugin ZIP.

The useful difference from plain JavaScript shows before the browser runs: the
store key, the state, the reducer, the action type and its `type` field, the
dispatched actions and the selectors form one contract that the Haxe compiler
checks. If they disagree, the compiler reports the source line. There is no
string-typed action bag and no `any`.

**QA tier: Tier B, capability showcase.** The check below runs the reducer's
tests with `wphx test`, builds the plugin with `wphx build`, installs its ZIP
in WordPress 7.0 through WordPress's upload installer, and uses the sidebar in
Chromium, including the failed and retried sync.

This is a foundation for Todo Studio, not the application itself. The state
is in memory: nothing is saved to WordPress, and it resets when the editor
reloads.

## The source

- [`src/todo/lab/Site.hx`](src/todo/lab/Site.hx) declares the plugin, slug
  `todo-lab`, and what it adds to the block editor, in this order:

  ```haxe
  WordPress.plugin({
      name: "Todo Data-Store Lab",
      description: "A block editor sidebar whose state lives in a typed WordPress data store, written in Haxe.",
      editor: [
          Editor.store(TodoStore.store),
          Editor.onLoad(TodoStore.watch),
          Editor.sidebar(TodoPanel.render, {title: "Todo data-store lab", postTypes: ["post"]})
      ]
  });
  ```

- [`src/todo/lab/TodoDomain.hx`](src/todo/lab/TodoDomain.hx): the immutable
  state, the closed set of action types, the action constructors, the pure
  reducer and the `remaining` selector. It sits next to `Site`, outside the
  editor package, so both `wphx test` and the editor script compile it.
- [`src/todo/lab/editor/TodoStore.hx`](src/todo/lab/editor/TodoStore.hx):
  the store, which `Editor.store` registers; `watch`, which `Editor.onLoad`
  calls to count the store's changes; and the command names the sidebar uses
  (`toggleTask`, `toggleReview`, `rehearseSync`).
- [`src/todo/lab/editor/TodoPanel.hx`](src/todo/lab/editor/TodoPanel.hx): the
  sidebar's content as HXX.
- [`src/todo/lab/editor/DataStoreStyles.hx`](src/todo/lab/editor/DataStoreStyles.hx):
  the sidebar's CSS.
- [`src/todo/lab/editor/import.hx`](src/todo/lab/editor/import.hx): the
  imports of every module in the editor package: the store API, the
  components, the React types, `__`, and `TodoDomain`, whose state, action
  and status types both modules use (see
  [Project layout](../../packages/cli/README.md#project-layout)).
- [`test/todo/lab/TodoDomainTest.hx`](test/todo/lab/TodoDomainTest.hx): tests
  of the reducer and the selector, with hand-written expected values.
- [`DataStore.hx`](../../packages/gutenberg/src/wordpress/hx/gutenberg/data/DataStore.hx),
  in the SDK, checks a store definition at compile time.

The store definition is small:

~~~haxe
static final key = StoreKey.literal("todo-lab/board");
public static final store:TypedDataStore<TodoState, TodoAction> = DataStore.define(key, TodoDomain.initial(), TodoDomain.reduce);
~~~

`DataStore.define` checks that the reducer takes the declared state and the
closed action type, returns the same state type, and that the action has a
string-compatible `type` field. `StoreKey.literal` checks the namespaced key.
`Editor.store` accepts only a field of type `TypedDataStore`. The operations
stay typed:

~~~haxe
final current:TodoState = DataStores.snapshot(store);
DataStores.send(store, TodoDomain.toggleTask("invite-review"));
~~~

`send` takes only this store's action type, so passing a string does not
produce a late Redux error: Haxe rejects the program.

## Build and check it

You need Docker with Compose v2, Haxe 4.3.7 through Lix 15.12.4, Node 22.17.0
with npm 10.9.2, PHP, Python 3 and Git. From the repository root:

~~~sh
bash scripts/examples/test-editor-examples.sh
~~~

Expect the last line `editor examples WordPress check passed`. CI runs the
same command in the `haxe (examples)` job. It builds `wphx`
first, then checks this example and the
[editor sidebar](../editor-sidebar/README.md).
[`scripts/examples/test-editor-examples.py`](../../scripts/examples/test-editor-examples.py)
lists every check. For this example it:

1. builds two copies with `wphx build` and requires byte-identical ZIPs; the
   plugin folder must hold exactly the main file, `includes/` and
   `editor/extensions.js` with `editor/extensions.asset.php`, and the script
   must depend on exactly `react-jsx-runtime`, `wp-components`, `wp-data`,
   `wp-editor`, `wp-i18n` and `wp-plugins`; then runs
   `wphx test --targets interp,php,node`, whose tests run on the Haxe
   interpreter, as PHP and as JavaScript, which the editor runs. Three of
   them check that completing a task leaves one remaining and keeps
   the old state unchanged, that review and priority change, and that a
   failed sync is followed by a recovered one;
2. starts WordPress 7.0 with MySQL, installs the ZIP through `Plugin_Upgrader`
   as the upload screen does, and activates it;
3. calls the adapter as WordPress does on `enqueue_block_editor_assets` and
   finds the script enqueued once, in the footer, with the slug as its text
   domain, and not enqueued beside `wp-edit-widgets`;
4. in Chromium (`scripts/examples/todo-data-store-lab-playwright.mjs`): opens
   a draft post, finds the script loaded once, opens the "Todo data-store lab"
   entry of the Options menu with the keyboard; sees "2" tasks remaining and
   `REV 0`, `SUB 0` in the footer; completes "Invite an editorial review" with
   the keyboard and sees "1" and a "Reopen" button; turns on "Require
   editorial review"; changes the priority from calm to focused; presses
   "Rehearse sync" and sees the button disabled while loading, but still with
   the focus, then "Offline
   rehearsal: no task data was lost."; clicks "Retry sync" and sees it
   disabled again, then "Preview synchronized through the native registry.";
   reads `REV 7` and at least 7 subscription calls in the footer; reaches
   every control with Tab, each with a visible focus; finds nothing with axe in
   the sidebar (WCAG 2.2 A and AA, see `docs/testing-strategy.md`); closes the sidebar and finds the focus
   back on its toolbar button; opens a draft page and finds no "Todo
   data-store lab" entry; removes the sidebar with
   `wp.plugins.unregisterPlugin`; and sees no console or page errors;
5. deactivates and deletes the plugin as the Plugins screen does.

Every expected value in those scripts is written by hand. The WordPress site
is removed when the script ends.

To run only the tests: `node ../../packages/cli/build/wphx.js test` in this
folder, after `npm --prefix packages/cli run build` from the repository root. Add
`--targets interp,php,node` to run them as PHP and as JavaScript too.

To leave a local site running so you can click through the sidebar:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh todo-data-store-lab
~~~

It builds the plugin with `wphx build` first if `build/wordpress` has none,
and prints the post editor URL and the local test login. Open the editor's
Options menu and choose **Todo data-store lab**. Stop the site and remove its
database with:

~~~sh
bash packages/gutenberg/scripts/start-example-server.sh todo-data-store-lab stop
~~~

## Try a safe change

Add a new value to `TodoActionType`, an action constructor, and a matching
reducer branch in `TodoDomain.hx`. Then add a test to `TodoDomainTest.hx` and
an HXX control in `TodoPanel.hx`. If you forget a type or send the wrong
action, the compiler stops at the mistake before the WordPress build begins.

## Not covered

- You cannot add or delete tasks; the three tasks are fixed in
  `TodoDomain.initial()`. Nothing is saved to WordPress, and there is no REST
  route.
- The sync is a rehearsal: a timer, not a network request.
- The store is registered only where the editor extensions script loads (the
  post editor and the site editor), not in the widgets editors.
- No test covers the site editor.
- One WordPress version (7.0), one database (MySQL), and Chromium only.
