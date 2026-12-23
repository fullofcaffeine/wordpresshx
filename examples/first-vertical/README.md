# First vertical: Recipe Cards

Recipe Cards is a small WordPress plugin for a food blog. It is written only in
Haxe and HXX. `wphx build` turns it into an ordinary plugin ZIP that a site
owner uploads through Plugins > Add New Plugin > Upload Plugin. The plugin has
no hand-written PHP, JavaScript, `block.json` or WordPress configuration.

This is the example for milestone M1 (`wordpresshx-sdk-plan.5`). It uses each
plugin capability on `main` once: an action, a filter, a public REST route, a
REST route that needs a capability, three REST routes that read posts and the
site's name from WordPress, a dynamic block whose front end is server HXX,
a second dynamic block whose server HXX lists posts that a loader read from
WordPress, and a settings page whose settings the first block, a public REST
route and the page's intro read.

**QA tier: Tier B, capability showcase.** One command builds this source with
`wphx build`, installs the ZIP in a fresh WordPress 7.0 site through
WordPress's own upload installer, uses every part of the plugin over HTTP and
in the block editor, and removes the plugin again. See
[What is checked](#what-is-checked-and-by-which-command).

## What the plugin does

| Part | Haxe source | What WordPress does with it |
| --- | --- | --- |
| Action `init` | `Kitchen.open` | Runs once in each request and marks the kitchen as open for that request. |
| Filter `the_title` | `Kitchen.labelRecipe` | A post titled `Recipe: Lemon pancakes` shows as `Lemon pancakes (recipe)`, with the suffix in the site's language. Other titles do not change. |
| Public REST route | `Kitchen.convert` | `GET /wp-json/recipe-cards/v1/convert/250` answers `{"grams":250,"ounces":9}` to anyone. |
| REST route for editors | `Kitchen.status` | `GET /wp-json/recipe-cards/v1/kitchen` answers `{"open":true}` to users who can `edit_posts`. WordPress answers 401 to visitors and 403 to other logged-in users. `open` is true because the `init` action ran first. |
| Public REST route that reads posts | `Kitchen.latest` (`Posts.list`, `SiteInfo.name`) | `GET /wp-json/recipe-cards/v1/latest` answers the site title and the five newest published blog posts, newest first, each as `{"id", "type", "status", "title", "slug", "link", "date"}`, with the date in UTC. The titles are the raw stored ones, so the title filter does not label them. |
| REST route for editors that reads drafts | `Kitchen.drafts` (`Posts.list`) | `GET /wp-json/recipe-cards/v1/drafts` answers, to users who can `edit_posts`, the two newest drafts they may read, as a JSON array of posts. An author gets their own drafts; an administrator gets everyone's. |
| Public REST route that reads one post | `Kitchen.post` (`Posts.find`) | `GET /wp-json/recipe-cards/v1/posts/<id>` answers a published post or page as one post object. A draft or a private post is found only for a user who may read it. `Kitchen.post` returns `Null<Post>`, so a trashed post, an attachment, a revision, a post of another type and a missing id answer 404 to everyone. |
| Dynamic block "Recipe card" (`recipe-cards/recipe`) | `Site.hx` (`Blocks.dynamicBlock`), `Recipe.hx`, `editor/RecipeEditor.hx`, `markup/RecipeCard.hx` | The editor shows the Haxe edit view: a dish name field, an "Add 5 minutes" button and a "Vegetarian" switch (`ToggleControl` from `@wordpress/components`) for the vegetarian flag. The post stores only the attributes. On each page view, WordPress calls the server HXX function `RecipeCard.render` with the attributes as one `Recipe` and then the settings. It writes the card with every value escaped: the cooking time while "Show cooking time" is checked, and the card footer unless it is empty. |
| Dynamic block "Latest recipes" (`recipe-cards/latest-recipes`) | `Site.hx` (`Blocks.dynamicBlock` with `load`), `LatestRecipes.hx`, `Kitchen.newest` (`Posts.list`), `editor/LatestRecipesEditor.hx`, `markup/LatestRecipesList.hx` | The editor shows "Latest recipes: 3", the number of posts the block lists, and a "Show one more" button that adds one. The post stores only that number, the attribute `count` (default 3). On each page view, the loader `Kitchen.newest`, Haxe in the plugin's private runtime, reads the `count` newest published blog posts through `Posts.list`, and the server HXX function `LatestRecipesList.render` takes them as `Array<Post>`. It writes `<section class="latest-recipes"><h2 class="latest-recipes__title">Latest recipes</h2><ul class="latest-recipes__list">` with one `<li class="latest-recipes__item">` per post, newest first, holding the stored title (not filtered by `the_title`) escaped as text, then `</ul></section>`. With no published post, `<p class="latest-recipes__empty">No recipes yet.</p>` takes the list's place. Drafts, scheduled, pending, private and trashed posts, pages and other post types are never listed, for any user. A count below 1 lists one post, and a count above 100 lists 100. "Latest recipes" and "No recipes yet." are translated with the text domain `recipe-cards`. |
| Public REST route that reads the settings | `Kitchen.card` | `GET /wp-json/recipe-cards/v1/card` answers the card footer and whether cards show the cooking time, such as `{"footer":"Cooked with Recipe Cards","showTime":true}` before anything is saved. |
| Settings > Recipe Cards | `CardSettings.hx`, `Site.hx` (`SettingsPage.of`), `Kitchen.cleanFooter`, `markup/SettingsIntro.hx` | A WordPress Settings API page with a text field, "Card footer" (trimmed to 60 characters, default "Cooked with Recipe Cards"), and a checkbox, "Show cooking time" (checked by default). Above the native form, the server HXX intro `SettingsIntro.render` shows the saved values. Only administrators (`manage_options`) can open and save it. |

The settings are the fields of one class, `CardSettings`: each field is one
WordPress option (`recipe_cards_footer`, `recipe_cards_show_time`), and its
initializer is the default. The block's render function, the `card` route and
the intro take the class as a parameter and read `settings.footer` and
`settings.showTime` (see
[Settings pages](../../packages/cli/README.md#settings-pages)).

The card's text, the settings intro and the title filter's suffix go
through `tr` and `trn`
([Translations](../../packages/cli/README.md#translations-tr-and-trn)), and
wphx translates the settings page's title, menu title and labels itself, all
with the text domain `recipe-cards`. Before translations, the card read:

```haxe
<if {settings.showTime}><p class="recipe-card__time">Ready in {recipe.minutes} minutes</p></if>
<if {recipe.vegetarian}><p class="recipe-card__tag">Vegetarian</p></if>
```

Now it reads (and says "Ready in 1 minute" for one minute):

```haxe
<if {settings.showTime}><p class="recipe-card__time">{trn(recipe.minutes, 'Ready in ${recipe.minutes} minute', 'Ready in ${recipe.minutes} minutes')}</p></if>
<if {recipe.vegetarian}><p class="recipe-card__tag">{tr("Vegetarian")}</p></if>
```

The `/wp-json/` paths need pretty permalinks. On any site,
`/?rest_route=/recipe-cards/v1/convert/250` reaches the same route.

## The files

The source you edit:

- [`src/recipe/cards/Site.hx`](src/recipe/cards/Site.hx): the plugin
  declaration, `WordPress.plugin({...})`, with its hooks, routes, settings
  page and block. The block's name, `recipe-cards/recipe`, is the plugin slug
  and the name of its attributes class.
- [`src/recipe/cards/Recipe.hx`](src/recipe/cards/Recipe.hx): the block's
  attributes, one field each, with its default as the field's initializer.
  The edit view changes them and the render function takes them as one
  `Recipe`, so the class lives next to `Site.hx`, outside the editor and
  markup packages.
- [`src/recipe/cards/LatestRecipes.hx`](src/recipe/cards/LatestRecipes.hx):
  the attributes of the latest recipes block: how many posts it lists.
- [`src/recipe/cards/CardSettings.hx`](src/recipe/cards/CardSettings.hx):
  the settings, one field per option, each initializer its default.
- [`src/recipe/cards/Kitchen.hx`](src/recipe/cards/Kitchen.hx): the hook
  callbacks, route handlers and the footer sanitizer. wphx compiles them with
  the Haxe PHP target into the plugin's private runtime and calls them from
  generated adapters that check each argument's type first. Three route
  handlers and the latest recipes block's loader, `newest`, read WordPress
  through `wordpresshx.api`, and `card` reads the settings.
- [`src/recipe/cards/markup/RecipeCard.hx`](src/recipe/cards/markup/RecipeCard.hx):
  the block's front end, server HXX compiled to PHP by reflaxe.php.
- [`src/recipe/cards/markup/LatestRecipesList.hx`](src/recipe/cards/markup/LatestRecipesList.hx):
  the latest recipes block's front end, server HXX that takes the block's
  attributes and the posts its loader read, and loops over them with `<for>`.
- [`src/recipe/cards/markup/SettingsIntro.hx`](src/recipe/cards/markup/SettingsIntro.hx):
  the settings page's intro, also server HXX. It takes the settings class.
- [`src/recipe/cards/editor/RecipeEditor.hx`](src/recipe/cards/editor/RecipeEditor.hx)
  and [`src/recipe/cards/editor/LatestRecipesEditor.hx`](src/recipe/cards/editor/LatestRecipesEditor.hx):
  the blocks' edit views, compiled to the editor script with Genes.
- [`src/recipe/cards/markup/import.hx`](src/recipe/cards/markup/import.hx)
  and [`src/recipe/cards/editor/import.hx`](src/recipe/cards/editor/import.hx):
  the imports of every module in the markup package and in the editor
  package, so those modules have no import lines. They are the files that
  `wphx new plugin` writes, without the editor file's React imports, which
  the block views do not use. The modules use `Recipe`,
  `CardSettings` and `LatestRecipes` without an import, because Haxe looks
  for a type in the parent packages too (see
  [Project layout](../../packages/cli/README.md#project-layout)).
- [`test/recipe/cards/KitchenTest.hx`](test/recipe/cards/KitchenTest.hx):
  tests of `Kitchen`'s route handlers, filter and footer sanitizer, which
  `npm test` (`wphx test`) runs on the Haxe interpreter. `cardReadsTheSettings`
  builds settings objects as `{}` (the defaults) and
  `{footer: "Serves four", showTime: false}`.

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
says what each step does. Do not run `npm install` in this directory: the
`@wordpress-hx/cli` dependency in `package.json` is not published, and the
linked `wphx` stands in for it.

Then build the plugin:

```sh
cd examples/first-vertical
wphx build
```

The build writes the plugin folder to `build/wordpress/recipe-cards/` and the
ZIP to `dist/recipe-cards.zip`. Both directories are ignored by Git. `wphx
check` runs the same checks without writing anything, and `wphx clean`
removes the files the build wrote.

`npm test` runs `wphx test`: it compiles `test/recipe/cards/KitchenTest.hx`
and `SiteTest.hx` with the plugin source, runs each test on the Haxe
interpreter, and prints `5 passed, 0 failed`. A test that throws makes it
exit with status 5. It needs no WordPress and no PHP.

`wphx dev`, run in the same directory, also needs Docker with Compose v2. It
builds the plugin, starts a WordPress 7.0/MariaDB site with the plugin
active (installed on the first start), and prints `✓ wordpress ready at http://127.0.0.1:8888/` (or the next
free port), then the `wp-admin` address, the user `wordpresshx_admin` and a
password kept for this site. `/?rest_route=/recipe-cards/v1/convert/250` at
that address answers `{"grams":250,"ounces":9}`. Log in to add the Recipe
card block to a post and to open Settings > Recipe Cards (see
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
command in the `haxe (examples)` job on every pull request that changes more
than documentation. It took about 2 minutes locally after the one-time setup.

Every expected value in the check is written by hand from this source and
from WordPress 7.0 behavior. In order, it:

1. **Builds** the committed source with `wphx build` in a temporary copy
   (`scripts/examples/test-first-vertical-build.py`). It checks that
   `dist/recipe-cards.zip` holds one `recipe-cards/` folder with exactly the
   plugin files the test lists, plus the compiled private runtime classes,
   with the bytes of the published folder, and that `block.json` and the
   editor script's dependencies and handle match the source. It runs
   `wp i18n make-pot` (WP-CLI 2.12.0, pinned in `docker/images.lock.json`)
   on the ZIP's folder, which must find exactly the 14 hand-written messages
   of the card, the latest recipes block, the intro, the title filter and the
   generated settings code.
   A `translators:` comment comes with the intro's "yes" (its `comment`
   option) and with each text with values except the title filter's, which
   stock Haxe compiles (`wordpresshx-khj.1.54`). "Vegetarian" and "no", which
   follow a commented text in the same template, have none.
2. **Installs and activates** the ZIP in a fresh WordPress 7.0/MariaDB site
   from the repository's pinned images, with `Plugin_Upgrader` run as the web
   server user, as Plugins > Add New Plugin > Upload Plugin does. The
   installed files equal the ZIP's files, and activation prints nothing.
3. **Checks the routes over HTTP:** `convert/250` and `convert/1000` answer
   9 and 35 ounces to a visitor; `convert/flour` matches no route (404); a
   value above Haxe's 32-bit `Int` range is a 400. `kitchen` answers 401 to a
   visitor, 403 to a subscriber, and `{"open":true}` to an administrator,
   which shows that the `init` action ran in that request.
   Then a helper replaces the blog posts with six published ones, one day
   apart, the newest titled `Recipe: Lemon <em>pancakes</em> & "syrup"`. It
   adds an author account with two drafts, two newer drafts by others, a
   private post, a trashed post, a page, an attachment, a revision and a post
   of the custom type `wphx_cookbook`. The users are a visitor, a subscriber,
   the author, an administrator, and the administrator's cookies without a
   REST nonce, which WordPress treats as a visitor. For all of them, `latest`
   answers the site title and the five newest published posts, newest first,
   with their ids, `post` and `publish`, the titles as stored (with `Recipe: `
   kept) and the slugs WordPress gave them. `drafts` answers 401 to the
   visitors, 403 to the subscriber, the author's own two drafts to the author,
   and the two newest drafts to the administrator, each with an empty slug.
   `posts/<id>` answers the published posts and the page to everyone; the
   author's draft only to the author and the administrator; the other drafts
   and the private post only to the administrator; and 404 for the trashed
   post, the attachment, the revision, the custom type and a missing id.
   The helper also stores a seventh published post, older than the others,
   titled `<script>alert("latest")</script> & <img src=x onerror=alert(1)>`.
   Three published pages hold the latest recipes block, with the default
   count, `{"count":10}` and `{"count":0}`. For every user, their public
   pages list the 3 newest published posts, all 7 (the hostile title last),
   and the newest one, each title escaped as text (`&lt;em&gt;`, `&amp;`,
   `&quot;`, `&lt;script&gt;`): never a draft, also not to its author or to
   the administrator, the private post, the trashed post, a page or the
   custom type.
4. **Checks the title filter:** a post titled `Recipe: Lemon pancakes` has
   the REST title `Lemon pancakes (recipe)` and shows it on its public page;
   a post titled `Pancake tips` does not change.
5. **Checks the settings page and its readers:** before anything is saved,
   the `card` route, a published card on its public page, the intro and the
   fields show the defaults (the default footer, the cooking time shown). A
   save with the page's nonce and the box unticked stores the footer as
   `Kitchen.cleanFooter` cuts it and the checkbox as `""`, and the page shows
   "Settings saved.", the stored values in the fields and the intro, with `&`
   escaped. The public card then shows the saved footer, escaped, without the
   cooking time, and the route answers the same; ticking the box again shows
   the cooking time again. A forged nonce gets 403 and stores nothing; a
   subscriber gets 403 for the page and for `options.php`. The check ends
   with the defaults saved again, which the editor check's cards show.
6. **Uses the block in the editor** with Playwright: inserts "Recipe card"
   through the block inserter, types the dish, clicks "Add 5 minutes", turns
   on the "Vegetarian" switch, and publishes. The post stores only the block comment
   with the changed attributes, and the public page shows the card that
   `RecipeCard.render` writes, together with the labelled title. It then
   reopens the post, types a dish with `&` key by key, clicks "Add 5 minutes"
   twice and turns the switch off. These edits make three undo levels: the
   WordPress 7.0 block editor puts changes in a row to the same attribute of
   a block into one level. The editor's Undo button, clicked three times,
   puts back first the switch, then the time, then the dish. After each
   click, the check reads the block's attributes and the edit view's field,
   time and switch, and only the one attribute has changed. Then nothing is
   left to undo. The Redo button, clicked three times, brings the edits back
   in the same order. The check saves and reloads the editor. The block opens
   valid with the redone values, the post stores them, and the public page
   shows them, with the `&` escaped. On a new page it
   inserts "Latest recipes", which shows "Latest recipes: 3", clicks "Show one
   more" and publishes: the page stores `{"count":4}` and its public page lists
   four posts. For this step the check turns on WordPress's `SCRIPT_DEBUG`,
   so the editor loads React's development build, which reports React's
   warnings. The check confirms that this build is loaded. The browser
   console shows no error and no warning in the whole step, and no script
   throws. WordPress 7.0 itself logs none here, so no message is allowed.
7. **Shows the plugin in German:** it gives the hand-written
   `scripts/examples/recipe-cards-de_DE.po` the plugin's references with
   WP-CLI's `update-po`, compiles it with `make-mo` and, for the editor
   script, `make-json`, puts both where WordPress.org language packs go
   (`wp-content/languages/plugins/recipe-cards-de_DE.mo` and
   `recipe-cards-de_DE-<md5 of editor/editor.js>.json`), and sets the site
   language to German. A card for one minute reads "Fertig in 1 Minute", a
   recipe title gets "(Rezept)", and the settings page shows the German
   title, menu entry, labels and intro, and the latest recipes block's
   heading reads "Neueste Rezepte". The translations of the card's tag,
   the menu title and a field label hold `<b>` and `&`, which the card and the
   settings page show as text, because server HXX and the generated settings
   code escape them. The title filter's suffix is not escaped: WordPress
   prints `the_title` as it is, so the German translation of it holds no
   markup. WordPress reports nothing done wrong
   (`_doing_it_wrong`), so no translation loaded too early: a must-use
   plugin (`scripts/examples/first-vertical-observer.php`) records those
   reports, and the check first sees it record a too-early load that it
   causes on purpose. In Playwright, the card's edit view in the block
   editor reads "Fertig in 1 Minute", "Vegetarisch: ja" and "Gericht", and
   its "Add 5 minutes" button shows the translation `<b>5</b> Minuten & mehr`
   as text (`scripts/examples/first-vertical-german-playwright.mjs`). The
   site goes back to English.
8. **Removes** the plugin as the Plugins screen's Deactivate and Delete links
   do. Its folder is gone, its routes answer 404, the title shows as stored,
   and the block comment renders nothing. Its generated `uninstall.php` has
   deleted both settings options, `recipe_cards_footer` and
   `recipe_cards_show_time`, and kept `recipe_cards_pro_license`, an option
   of another plugin with the same prefix, and the site title. The example
   declares no uninstall code: a plugin with settings deletes them by default
   ([Activation, deactivation and uninstall](../../packages/cli/README.md#activation-deactivation-and-uninstall)).
9. **Repeats steps 2 to 5 and 8 on PHP 7.4**, with the same ZIP in a second
   fresh WordPress 7.0 site. PHP 7.4 is the lowest PHP that the plugin's
   header accepts (`Requires PHP: 7.4`). Every HTTP answer must come from PHP
   7.4.33, and PHP must log no error, warning, notice or deprecation. There
   is no official WordPress 7.0 image for PHP 7.4, so
   `docker/wordpress/php-floor.Dockerfile` puts the WordPress 7.0 files into
   the official WordPress image for PHP 7.4. Three changed copies of the ZIP,
   with PHP 8 syntax, a notice and stray output, must each fail the check.

## Not covered

- The filter does not read the settings.
- `wphx dev` with this example is checked only up to its ready line and
  login, one route answer, a login with the printed password, the settings
  page as the administrator, and a Ctrl-C exit that removes the site's Docker
  containers and network and keeps its volumes
  (`scripts/examples/test-quick-start.sh`, in the `haxe (cli)` CI
  job, which also runs `npm test` here). Rebuilds after a source change, the block, and
  saving the settings under `wphx dev` are not checked.
- `npm test` runs the tests on the Haxe interpreter, not as PHP in WordPress.
- The check uses one WordPress version (7.0), one database (MariaDB), the
  default theme, and Chromium. The editor (step 6) and the German text
  (step 7) are checked on PHP 8.4 only, and PHP 8.0 to 8.3 not at all. Installing over an older version of the plugin
  and PclZip extraction are not checked for this example.
- Undo and redo are checked with the editor's toolbar buttons, not with the
  keyboard shortcuts, and only for the recipe card. Only step 6 runs with
  `SCRIPT_DEBUG`. The German edit view in step 7 runs with the minified
  scripts and fails only on console errors.
- A browser error in the edit view is not traced back to its Haxe line:
  `wphx build` writes no source maps for the editor script yet (the ADR-014
  debug companion, `wordpresshx-g8.4`).
- The limits of the capabilities apply: `String`, `Int` and `Bool` block
  attributes only; no server-rendered preview in the editor; no stylesheet,
  so the card is unstyled; the edit view's texts have no `translators:`
  comment yet (they need Genes' typed leading comment,
  `wordpresshx-khj.1.70`). The latest recipes block shows titles without
  links, because a loader cannot pass a `ValidatedUrl` to markup yet, and the
  empty state ("No recipes yet.") is not rendered by this check, since the
  site always has published posts by then.
- The ZIP has no `readme.txt`, so it suits upload but not the WordPress.org
  plugin directory.
