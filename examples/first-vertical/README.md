# First vertical: Recipe Cards

Recipe Cards is a WordPress plugin for a food blog. The author writes each
recipe once, with its cooking time, servings and courses. The recipe has a page
of its own, and any post can show it as a card. When the recipe changes, every
card changes with it.

The plugin is written only in Haxe and HXX. `wphx build` turns it into an
ordinary plugin ZIP that a site owner uploads through Plugins > Add New Plugin >
Upload Plugin. It has no hand-written PHP, JavaScript, `block.json` or WordPress
configuration, and it uses only the public WordPressHx API.

**QA tier: Tier B, capability showcase.** One command builds this source with
`wphx build`, installs the ZIP in a fresh WordPress 7.0 site through
WordPress's own upload installer, uses every part of the plugin over HTTP and
in the block editor, and removes the plugin again. See
[What is checked](#what-is-checked-and-by-which-command).

## What the plugin does

| For the site owner | Haxe source | What WordPress gets |
| --- | --- | --- |
| **Recipes** in the admin menu: each has a name, steps, a picture, a cooking time, servings and a "Vegetarian" mark | `Recipe.hx`, `PostTypes.of` in `Site.hx` | The post type `recipe_cards_recipe`, with pages at `/recipes/<name>/` and a list at `/recipes/`. Each field of `Recipe` is a custom field, such as `_recipe_cards_minutes`. `Kitchen.atLeastOne` raises a cooking time or servings below 1 to 1, wherever they are saved from. |
| The **Recipe details** panel in the editor | `Editor.metaPanel` in `Site.hx` | A panel of the settings sidebar with a control for each field. Undo and Save work as for the rest of the recipe. |
| **Courses**, such as Dessert | `Course.hx`, `Taxonomies.of` in `Site.hx` | The taxonomy `recipe_cards_course`, with a page for each course at `/courses/<name>/`. |
| The **Recipe card** block, for any post or page | `Card.hx`, `editor/CardEditor.hx`, `BlockRecipes.chosen`, `markup/RecipeCard.hx` | A dynamic block that stores only the ID of the recipe. The author chooses from a list, which the edit view gets from the plugin's own REST route. On each page view, the server HXX draws the card from the recipe as it is now. A card of a recipe that is not published shows nothing. Below the choice, the author can correct the cooking time: "Save in the recipe" changes the recipe itself, through the route `PATCH /recipes/<id>`. |
| The **Ingredient** block, for the steps of a recipe or any post | `Ingredient.hx`, `Units.hx`, `editor/IngredientViews.hx` | A static block: the author types "flour" and 250, and the post stores the paragraph "250 g flour (9 oz)". It needs no PHP to show, and it stays when the plugin is gone. |
| The **Latest recipes** block | `LatestRecipes.hx`, `editor/LatestRecipesEditor.hx`, `BlockRecipes.newest`, `markup/LatestRecipesList.hx` | A dynamic block that lists the newest published recipes, 3 or as many as the author chooses. |
| The cooking time beside each recipe's name, as in "Lemon pancakes (35 min)" | `Kitchen.labelRecipe` | A filter of `the_title`. The stored name does not change. |
| "Name of the dish" in the empty title of a new recipe | `Kitchen.askForDish` | A filter of `enter_title_here`. |
| **Settings > Recipe Cards**: the line under every card, and whether to show cooking times | `CardSettings.hx`, `SettingsPage.of` in `Site.hx`, `Kitchen.cleanFooter`, `markup/SettingsIntro.hx` | A Settings API page for administrators. Each field is one option, such as `recipe_cards_footer`. The card, the list and the title filter take the settings as a parameter. |
| Recipes for an app or another site | `Kitchen.recipes`, `Kitchen.recipe`, `Kitchen.convert` | Three public REST routes. `GET /wp-json/recipe-cards/v1/recipes` gives the published recipes by name, and `?course=dessert` those of one course; `/recipes/<id>` gives one recipe, and 404 for one that the user may not read; `/convert/250` answers `{"grams":250,"ounces":9}`. |
| A correction of a recipe, from its card or from an app | `Kitchen.correct` | One route that writes: `PATCH /wp-json/recipe-cards/v1/recipes/<id>` with a body such as `{"minutes":40}`, for users who may write posts. It changes only the fields that the body has, and only of a recipe that the user may edit. Any other recipe is a 404. |

All parts share one model, `Recipe`. The panel and the `PATCH` route change its
fields, and the blocks, the routes and the title filter read them. A field with
another name or type is a compile error in each of them. `Kitchen.facts` is the
one place that turns a stored recipe into what a card or a route shows
(`RecipeFacts`). `Units` converts grams to ounces for the route, in PHP, and for
the ingredient block, in JavaScript.

All text goes through `tr` and `trn`
([Translations](../../packages/cli/README.md#translations-tr-and-trn)), with the
text domain `recipe-cards`, so a German site says "Fertig in 1 Minute". Only the
line of an ingredient is not translated: it is part of the post, as the author
wrote it.

The addresses above need pretty permalinks. On any site,
`/?rest_route=/recipe-cards/v1/convert/250` reaches the same route.

### If a site used the earlier Recipe Cards

The first version of this example had no recipes of its own: the card block
held a dish, a time and a mark itself. WordPress finds everything by its name,
so a site with that build notices:

- The block is now `recipe-cards/card`. A post with the old `recipe-cards/recipe`
  block keeps its comment, shows nothing in its place, and the editor calls the
  block unsupported.
- "Latest recipes" lists recipes, not blog posts, and a blog post titled
  "Recipe: ..." keeps that title.
- The routes `/kitchen`, `/latest`, `/drafts`, `/posts/<id>` and `/card` are gone.
- The settings stay as they are.
- After an update without a new activation, open Settings > Permalinks and save,
  so that WordPress knows the addresses of the recipes.

When the plugin is deleted, its settings go. The recipes, with their fields and
courses, are the site owner's own and stay in the database: they are there again
when the plugin is. The text of an ingredient is part of its post, so it stays on
the page.

## The files

- [`Site.hx`](src/recipe/cards/Site.hx) declares the plugin,
  `WordPress.plugin({...})`. Start there.
- [`Recipe.hx`](src/recipe/cards/Recipe.hx) and
  [`Course.hx`](src/recipe/cards/Course.hx) are the post type and the taxonomy.
  [`Card.hx`](src/recipe/cards/Card.hx),
  [`LatestRecipes.hx`](src/recipe/cards/LatestRecipes.hx) and
  [`Ingredient.hx`](src/recipe/cards/Ingredient.hx) are the attributes of
  the blocks, and [`CardSettings.hx`](src/recipe/cards/CardSettings.hx) the
  settings. In each, a field's initializer is its default.
- [`Kitchen.hx`](src/recipe/cards/Kitchen.hx) has the hook callbacks, the route
  handlers and the sanitizers, and
  [`BlockRecipes.hx`](src/recipe/cards/BlockRecipes.hx) the loaders of the
  blocks. wphx compiles both to PHP and calls them from generated adapters that
  check each argument's type first.
  [`RecipeFacts.hx`](src/recipe/cards/RecipeFacts.hx) is what they give away.
- [`Units.hx`](src/recipe/cards/Units.hx) needs neither WordPress nor a browser.
  It is compiled twice, to PHP and to JavaScript.
- [`markup/`](src/recipe/cards/markup) holds server HXX: the front end of the
  card and the list, and the settings page's intro. reflaxe.php compiles it to
  PHP that escapes every value.
- [`editor/`](src/recipe/cards/editor) holds the edit views of the blocks and
  what the ingredient block stores, which Genes compiles to the editor script.
- The `import.hx` of [`markup/`](src/recipe/cards/markup/import.hx) and of
  [`editor/`](src/recipe/cards/editor/import.hx) hold the imports of every
  module in their package.
- [`test/recipe/cards/`](test/recipe/cards) tests the functions of `Kitchen` that
  do not read WordPress, and `Units`.

`wphx new plugin recipe-cards` created the project; the directory was then
renamed to `first-vertical`. These files came from that command and stay as
it wrote them: `wordpress-hx.json`, `.wphx/project.lock.json`,
`.wphx/bootstrap/project.hxml`, `.haxerc`, `package.json`,
`package-lock.json`, `.gitignore`, `assets/.gitkeep` and
`test/recipe/cards/SiteTest.hx`.

## Build it

The `wphx` CLI is not published yet, so build it from this checkout first. You
need Lix with Haxe 4.3.7 (`npm install --global lix@15.12.4`, then
`lix install haxe 4.3.7 --global`), a Node in
`^22.17.0 || ^24.11.0 || ^26.1.0` with its npm, PHP 8, Python 3 and curl. From
the repository root:

```sh
npm --prefix packages/cli run build
(cd packages/cli && npm link)
```

The first command installs the pinned libraries and tools and writes
`packages/cli/build/wphx.js`; the second puts `wphx` on your `PATH`.
[`packages/cli/README.md`](../../packages/cli/README.md#build-wphx-from-this-checkout)
says what each step does.

Then build the plugin:

```sh
cd examples/first-vertical
wphx build
```

The build writes the plugin folder to `build/wordpress/recipe-cards/` and the
ZIP to `dist/recipe-cards.zip`. Both directories are ignored by Git. `wphx
check` runs the same checks without writing anything, and `wphx clean`
removes the files the build wrote.

`npm test` runs `wphx test`: it compiles the three classes of
`test/recipe/cards/` with the plugin source, runs each test on the Haxe
interpreter, and prints `6 passed, 0 failed`. A test that throws makes it
exit with status 5. It needs no WordPress and no PHP.
`wphx test --targets interp,php,node` runs them as PHP and as JavaScript too.

`wphx dev`, run in the same directory, also needs Docker with Compose v2. It
builds the plugin, starts a WordPress 7.0/MariaDB site with the plugin
active (installed on the first start), and prints `✓ wordpress ready at http://127.0.0.1:8888/` (or the next
free port), then the `wp-admin` address, the user `wordpresshx_admin` and a
password kept for this site. `/?rest_route=/recipe-cards/v1/convert/250` at
that address answers `{"grams":250,"ounces":9}`. Log in to write a recipe,
to add its card to a post and to open Settings > Recipe Cards (see
[Not covered](#not-covered) for what is checked there). Ctrl-C stops it and
keeps the site: the next start has the same content and password.
`wphx dev --fresh` replaces it with a new, empty site and a new password.

## What is checked, and by which command

Run this from the repository root. It needs Docker with Compose v2 and the
tools listed under [Build it](#build-it); it builds `wphx` itself with the
command above:

```sh
bash scripts/examples/test-first-vertical.sh
```

Expect the last line `first-vertical WordPress check passed`. CI runs the same
command in the `haxe (examples)` job on each push to `main`, and on a pull
request whose files can affect the example. It took about 2 minutes locally after the one-time setup.

Every expected value in the check is written by hand from this source and
from WordPress 7.0 behavior. In order, it:

1. **Builds** the committed source with `wphx build` in a temporary copy. The
   ZIP must hold exactly the files that the test lists, and
   `wp i18n make-pot` must find exactly the listed texts in it.
2. **Installs and activates** the ZIP in a fresh WordPress 7.0 site with
   MariaDB, as Plugins > Add New Plugin > Upload Plugin does.
3. **Reads the recipes** over HTTP as a visitor, a subscriber, an author, an
   administrator, and with the administrator's cookies but no REST nonce, which
   WordPress treats as a visitor. The site holds published recipes, one with a
   password, and draft, pending, scheduled, private and trashed ones, a blog post
   and a page. The lists and both blocks show only published recipes, to every
   user. `/recipes/<id>` answers a draft only to a user who may read it. A recipe
   named `<script>alert("latest")</script> & <img src=x onerror=alert(1)>` shows
   as text everywhere.
4. **Saves a recipe's fields** through core's REST API: an author may change
   their own draft, 0 minutes become 1, a text for the minutes is refused, and a
   visitor and a subscriber are refused. Then **corrects recipes** through the
   plugin's own `PATCH` route: a visitor, a subscriber and an administrator
   without a nonce are refused, an author reaches only their own recipe, a field
   that is left out keeps its value, and a body with a text for a number, a number
   beyond 32 bits, an unknown field or no object changes nothing.
5. **Uses the settings page**: the defaults, a save with the page's nonce, a
   forged nonce and a subscriber. The card, the list and the recipe's title
   follow the saved values.
6. **Sends hostile requests**: to the URL of each PHP file of the plugin, to the
   editor's preview route, and a changed settings form. A copy of the plugin
   without its protections must fail each of these checks.
7. **Uses the editor** with Playwright and React's development build: writes a
   recipe with its fields and course, chooses it for a card from the list,
   corrects its cooking time in the card and sees the recipe and the public card
   follow, writes ingredients, chooses another recipe, uses Undo and Redo, and
   adds the list block. The console must stay empty.
8. **Checks accessibility**: the three edit views and the recipe's panel with only the
   keyboard, and axe-core on them and on the public pages.
9. **Shows the plugin in German**, from a hand-written translation that WP-CLI
   compiles: the card, the title, the settings page, the admin menu, the edit
   view and the panel. A translation with `<b>` and `&` shows as text.
10. **Updates** the plugin on the upload screen: version 0.1.0, with one field and
    one setting more and one block less, over the active version, and then the old
    version back. The settings, the recipe, its card and its route stay as they
    were, and no file of the other version is left.
11. **Removes** the plugin: its files, options and routes are gone, and the
    recipe, its fields and its course are still in the database, and an
    ingredient is still on its page. A second build
    is then installed, and the recipe is back.
12. **Repeats steps 2 to 6 and the removal on PHP 7.4**, the lowest PHP that the
    plugin's header accepts. PHP must log no error, warning, notice or
    deprecation.

The scripts are `scripts/examples/test-first-vertical*.py` and the
`first-vertical-*` files beside them; the comment at the top of
[`test-first-vertical.py`](../../scripts/examples/test-first-vertical.py)
describes each step.

## Not covered

- The card has no stylesheet, so it looks as the theme makes it look.
- The list in the card's edit view holds the first 100 recipes by name.
- In the editor's list, a name with `&` that an author without the right to
  write HTML saved shows as `&amp;` (`wordpresshx-khj.2.8`). The public pages
  show it right.
- A correction that WordPress does not allow is a 404, not a 403: a handler can
  answer a record or "not found" and nothing else (`wordpresshx-khj.1.42`). The
  card can correct only the cooking time; the route takes the three fields.
- `/recipes/<id>` and the card show the cooking time and servings of a recipe
  that has a password. WordPress protects only the steps and the excerpt.
- `wphx dev` with this example is checked only up to its ready line and
  login, one route answer, a login with the printed password, the settings
  page as the administrator, and a Ctrl-C exit that removes the site's Docker
  containers and network and keeps its volumes
  (`scripts/examples/test-quick-start.sh`, in the `haxe (cli)` CI
  job, which also runs `npm test` here).
- `npm test` runs the tests on the Haxe interpreter, not as PHP in WordPress.
- The check uses one WordPress version (7.0), one database (MariaDB), the
  default theme, and Chromium, with plain permalinks. The editor and the German
  text are checked on PHP 8.4 only, and PHP 8.0 to 8.3 not at all.
- `wphx trace` shows the Haxe line of an error in the browser or in PHP, but
  this check does not run it.
- The example builds a private ZIP with `Update URI: false` and no directory
  readme. The current WordPress check builds a second ZIP from a temporary
  copy with [a readme and directory URL](../../packages/cli/README.md#preparing-a-plugin-for-wordpressorg).
  It runs Plugin Check 2.2.0 on both installed ZIPs and requires the second
  to have no errors. Warnings are allowed. Neither ZIP is submitted.
- An editor sidebar and a data store are not part of this plugin. The examples
  [Editor sidebar](../editor-sidebar/README.md) and
  [Todo data-store lab](../todo-data-store-lab/README.md) show them.
