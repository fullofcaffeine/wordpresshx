# First vertical: Recipe Cards

Recipe Cards is a small WordPress plugin for a food blog. It is written only in
Haxe and HXX. `wphx build` turns it into an ordinary plugin ZIP that a site
owner uploads through Plugins > Add New Plugin > Upload Plugin. The plugin has
no hand-written PHP, JavaScript, `block.json` or WordPress configuration.

This is the example for milestone M1 (`wordpresshx-sdk-plan.5`). It uses each
plugin capability on `main` once: an action, a filter, a public REST route, a
REST route that needs a capability, a dynamic block whose front end is server
HXX, and a settings page.

**QA tier: Tier B, capability showcase.** One command builds this source with
`wphx build`, installs the ZIP in a fresh WordPress 7.0 site through
WordPress's own upload installer, uses every part of the plugin over HTTP and
in the block editor, and removes the plugin again. See
[What is checked](#what-is-checked-and-by-which-command).

## What the plugin does

| Part | Haxe source | What WordPress does with it |
| --- | --- | --- |
| Action `init` | `Kitchen.open` | Runs once in each request and marks the kitchen as open for that request. |
| Filter `the_title` | `Kitchen.labelRecipe` | A post titled `Recipe: Lemon pancakes` shows as `Lemon pancakes (recipe)`. Other titles do not change. |
| Public REST route | `Kitchen.convert` | `GET /wp-json/recipe-cards/v1/convert/250` answers `{"grams":250,"ounces":9}` to anyone. |
| REST route for editors | `Kitchen.status` | `GET /wp-json/recipe-cards/v1/kitchen` answers `{"open":true}` to users who can `edit_posts`. WordPress answers 401 to visitors and 403 to other logged-in users. `open` is true because the `init` action ran first. |
| Dynamic block "Recipe card" | `editor/Editor.hx`, `editor/RecipeEditor.hx`, `markup/RecipeCard.hx` | The editor shows the Haxe edit view: a dish name field, an "Add 5 minutes" button and a button that turns the vegetarian flag on or off. The post stores only the attributes. On each page view, WordPress calls the server HXX function `RecipeCard.render`, which writes the card with every value escaped. |
| Settings > Recipe cards | `Site.hx` (`SettingsPage.options`), `Kitchen.cleanFooter`, `Kitchen.keepShowTime`, `markup/SettingsIntro.hx` | A WordPress Settings API page with a text field, "Card footer" (trimmed to 60 characters), and a checkbox, "Show cooking time". Above the native form, the server HXX intro `SettingsIntro.render` shows the saved values. Only administrators (`manage_options`) can open and save it. |

The block, the filter and the routes do not read the settings yet; only the
settings page's intro receives them. WordPressHx can now pass a setting to a
hook callback, a route handler or a render function as a parameter named after
it (see
[Settings in hooks, routes, and render functions](../../packages/cli/README.md#settings-in-hooks-routes-and-render-functions)),
and a follow-up will use that here (`wordpresshx-sdk-plan.5.17`).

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
- [`src/recipe/cards/markup/SettingsIntro.hx`](src/recipe/cards/markup/SettingsIntro.hx):
  the settings page's intro, also server HXX. It takes one parameter per
  setting, named after the option.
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

Run this from the repository root. It needs Docker with Compose v2 and the
tools listed under [Build it](#build-it); it installs the libraries and
compiles `wphx` itself, in a temporary directory:

```sh
bash scripts/examples/test-first-vertical.sh
```

Expect the last line `first-vertical WordPress check passed`. CI runs the same
command in the `haxe (compiler)` job on every pull request that changes more
than documentation. It took about 2 minutes locally after the one-time setup.

Every expected value in the check is written by hand from this source and
from WordPress 7.0 behavior. In order, it:

1. **Builds** the committed source with `wphx build` in a temporary copy
   (`scripts/examples/test-first-vertical-build.py`). It checks that
   `dist/recipe-cards.zip` holds one `recipe-cards/` folder with exactly the
   plugin files the test lists, plus the compiled private runtime classes,
   with the bytes of the published folder, and that `block.json` and the
   editor script's dependencies match the source.
2. **Installs and activates** the ZIP in a fresh WordPress 7.0/MariaDB site
   from the repository's pinned images, with `Plugin_Upgrader` run as the web
   server user, as Plugins > Add New Plugin > Upload Plugin does. The
   installed files equal the ZIP's files, and activation prints nothing.
3. **Checks the routes over HTTP:** `convert/250` and `convert/1000` answer
   9 and 35 ounces to a visitor; `convert/flour` matches no route (404); a
   value above Haxe's 32-bit `Int` range is a 400. `kitchen` answers 401 to a
   visitor, 403 to a subscriber, and `{"open":true}` to an administrator,
   which shows that the `init` action ran in that request.
4. **Checks the title filter:** a post titled `Recipe: Lemon pancakes` has
   the REST title `Lemon pancakes (recipe)` and shows it on its public page;
   a post titled `Pancake tips` does not change.
5. **Checks the settings page:** an administrator sees the heading, the intro
   and the form, with both fields and the intro at their defaults; a save with
   the page's nonce stores the footer as `Kitchen.cleanFooter` cuts it and the
   checkbox as `"1"`, and the page shows "Settings saved.", the stored values
   in the fields, and the same values in the intro, with `&` escaped in both; a forged nonce gets 403 and
   stores nothing; a subscriber gets 403 for the page and for `options.php`.
6. **Uses the block in the editor** with Playwright: inserts "Recipe card"
   through the block inserter, types the dish, clicks "Add 5 minutes" and the
   vegetarian button, and publishes. The post stores only the block comment
   with the changed attributes, and the public page shows the card that
   `RecipeCard.render` writes, together with the labelled title. It then
   reopens the post, changes the dish to one with `&`, the time and the flag,
   and saves; the public page follows, with the `&` escaped. The editor logs
   no errors.
7. **Removes** the plugin as the Plugins screen's Deactivate and Delete links
   do. Its folder is gone, its routes answer 404, the title shows as stored,
   and the block comment renders nothing.

## Not covered

- The block, the filter and the routes do not read the settings yet
  (`wordpresshx-sdk-plan.5.17`).
- `wphx dev` with this example is untested.
- The check uses one WordPress version (7.0), one database (MariaDB), the
  default theme, and Chromium. Installing over an older version of the plugin
  and PclZip extraction are not checked for this example.
- The limits of the capabilities apply: one block per plugin; `String`,
  `Int` and `Bool` block attributes only; no server-rendered preview in the
  editor; no stylesheet, so the card is unstyled; no translations.
- The ZIP has no `readme.txt`, so it suits upload but not the WordPress.org
  plugin directory.
