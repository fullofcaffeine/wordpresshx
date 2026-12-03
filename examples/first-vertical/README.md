# First vertical: Recipe Cards

Recipe Cards is a small WordPress plugin for a food blog. It is written only in
Haxe and HXX. `wphx build` turns it into an ordinary plugin ZIP that a site
owner uploads through Plugins > Add New Plugin > Upload Plugin. The plugin has
no hand-written PHP, JavaScript, `block.json` or WordPress configuration.

This is the example for milestone M1 (`wordpresshx-sdk-plan.5`). It uses each
plugin capability on `main` once: an action, a filter, a public REST route, a
REST route that needs a capability, a dynamic block whose front end is server
HXX, and a settings page.

**QA tier: Tier C, compile-only snippet, for now.** The check below builds
this source with `wphx build` and checks the plugin ZIP. No check installs
this example in WordPress yet. The real-WordPress check is
`wordpresshx-sdk-plan.5.8`. Until it lands, each capability is runtime-tested
only with the scaffold test plugins listed in
[What works today](../../README.md#what-works-today), not with this source.

## What the plugin does

| Part | Haxe source | What WordPress does with it |
| --- | --- | --- |
| Action `init` | `Kitchen.open` | Runs once in each request and marks the kitchen as open for that request. |
| Filter `the_title` | `Kitchen.labelRecipe` | A post titled `Recipe: Lemon pancakes` shows as `Lemon pancakes (recipe)`. Other titles do not change. |
| Public REST route | `Kitchen.convert` | `GET /wp-json/recipe-cards/v1/convert/250` answers `{"grams":250,"ounces":9}` to anyone. |
| REST route for editors | `Kitchen.status` | `GET /wp-json/recipe-cards/v1/kitchen` answers `{"open":true}` to users who can `edit_posts`. WordPress answers 401 to visitors and 403 to other logged-in users. `open` is true because the `init` action ran first. |
| Dynamic block "Recipe card" | `editor/Editor.hx`, `editor/RecipeEditor.hx`, `markup/RecipeCard.hx` | The editor shows the Haxe edit view: a dish name field, an "Add 5 minutes" button and a button that turns the vegetarian flag on or off. The post stores only the attributes. On each page view, WordPress calls the server HXX function `RecipeCard.render`, which writes the card with every value escaped. |
| Settings > Recipe cards | `Site.hx` (`SettingsPage.options`), `Kitchen.cleanFooter`, `Kitchen.keepShowTime` | A WordPress Settings API page with a text field, "Card footer" (trimmed to 60 characters), and a checkbox, "Show cooking time". Only administrators (`manage_options`) can open and save it. |

The block, the filter and the routes do not read the settings yet. WordPressHx
has no typed way to read a plugin's own option from a hook callback, a route
handler or a render function (`wordpresshx-sdk-plan.5.17`).

The `/wp-json/` paths need pretty permalinks. On any site,
`/?rest_route=/recipe-cards/v1/convert/250` reaches the same route.

## The files

The source you edit:

- [`src/recipe/cards/Site.hx`](src/recipe/cards/Site.hx): the plugin
  declaration, `WordPress.plugin({...})`, with its hooks, routes and settings
  page.
- [`src/recipe/cards/Kitchen.hx`](src/recipe/cards/Kitchen.hx): the hook
  callbacks, route handlers and setting sanitizers. wphx compiles them with
  the Haxe PHP target into the plugin's private runtime and calls them from
  generated adapters that check each argument's type first.
- [`src/recipe/cards/markup/RecipeCard.hx`](src/recipe/cards/markup/RecipeCard.hx):
  the block's front end, server HXX compiled to PHP by reflaxe.php.
- [`src/recipe/cards/editor/`](src/recipe/cards/editor): the block, compiled
  to the editor script with Genes. `Editor.hx` declares it,
  `RecipeAttributes.hx` lists its attributes and defaults, and
  `RecipeEditor.hx` is the edit view.

`wphx new plugin recipe-cards` created the project; the directory was then
renamed to `first-vertical`. These files came from that command and stay as
it wrote them: `wordpress-hx.json`, `.wphx/project.lock.json`,
`.wphx/bootstrap/project.hxml`, `.haxerc`, `package.json`,
`package-lock.json`, `.gitignore`, `assets/.gitkeep` and
`test/recipe/cards/SiteTest.hx`.

## Build it

The `wphx` CLI is not published yet, so compile it from this checkout first.
You need Haxe 4.3.7 selected through Lix 15.12.4, Node 22.17.0 with npm
10.9.2, PHP 8, Python 3 and Git. Run these commands once, from the repository
root:

```sh
(cd packages/cli && lix download)
(cd packages/gutenberg && lix download)
(cd packages/hxx && lix download)
"$(dirname "$(command -v lix)")/haxelib" install reflaxe 4.0.0-beta
npm --prefix packages/gutenberg/build-tooling ci --ignore-scripts
bash scripts/php-quality/install.sh

wphx_dir="$HOME/.cache/wordpresshx-wphx"   # any empty directory outside the checkout
(cd packages/cli && haxe profiles/wphx.hxml -js "$wphx_dir/index.js")
python3 packages/cli/scripts/add-node-shebang.py "$wphx_dir/index.js"
bash scripts/php-quality/expose-runtime.sh "$wphx_dir"
bash scripts/scaffold/expose-browser-sdk.sh "$wphx_dir"
alias wphx="node $wphx_dir/index.js"
```

Then build the plugin:

```sh
cd examples/first-vertical
wphx build
```

The build writes the plugin folder to `build/wordpress/recipe-cards/` and the
ZIP to `dist/recipe-cards.zip`. Both directories are ignored by Git. `wphx
check` runs the same checks without writing anything, and `wphx clean`
removes the files the build wrote.

## What is checked, and by which command

`python3 scripts/examples/test-first-vertical-build.py <compiled-wphx-dir>`
copies the committed source of this directory to a temporary directory and
runs `wphx build` there. It checks that:

- the build publishes, including the block's editor script;
- `dist/recipe-cards.zip` holds one `recipe-cards/` folder with exactly the
  plugin files the test lists by hand, plus the compiled private runtime
  classes (including `Kitchen`), with the bytes of the published plugin
  folder;
- `block.json` and the editor script's WordPress dependencies match what the
  source declares, written by hand in the test.

`bash scripts/scaffold/test-production.sh plugins` runs it after compiling the
CLI. CI runs that command in the `haxe (scaffold-plugins)` job.

## Not covered

- No check installs this example in WordPress yet: activation, the hooks, the
  REST routes, the settings page and the block in the editor and on the front
  end are `wordpresshx-sdk-plan.5.8`.
- The block, the filter and the routes do not read the settings yet
  (`wordpresshx-sdk-plan.5.17`).
- `wphx dev` with this example is untested.
- The limits of the capabilities apply: one block per plugin; `String`,
  `Int` and `Bool` block attributes only; no server-rendered preview in the
  editor; no stylesheet, so the card is unstyled; no translations.
- The ZIP has no `readme.txt`, so it suits upload but not the WordPress.org
  plugin directory.
