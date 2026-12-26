<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo-dark.svg">
    <img src="docs/assets/logo-light.svg" alt="WordPressHx" width="420">
  </picture>
</h1>

**Write a WordPress plugin, block or theme once, in one typed language. The mistakes that WordPress lets through stop the build, each with its fix, for you and for your AI agent.**

The language is [Haxe](https://haxe.org): it reads much like TypeScript, has HTML-like markup built in, and compiles to PHP and JavaScript. `wphx build` gives you an ordinary plugin ZIP: plain PHP, JavaScript and `block.json` that installs like any other. The server needs no Haxe and no Node. WordPress itself is not forked, patched or replaced.

> **Pre-release, to evaluate only.** Checked end to end in WordPress 7.0, the only version tested. No package is published, so do not ship with it.

<p align="center">
  <img src="docs/assets/recipe-card-demo.gif" width="800" alt="In the WordPress block editor, somebody types /recipe, inserts the Recipe card block, and chooses the recipe Lemon ricotta pancakes from its list. The card says: Ready in 35 minutes. They change the cooking time to 40 and press Save in the recipe, and the card says: Ready in 40 minutes.">
</p>
<p align="center"><em>The Recipe card block from our <a href="examples/first-vertical/README.md">example plugin</a>, written in Haxe, in the WordPress 7.0 editor. It gets the recipes from the plugin's own REST routes and corrects one there.</em></p>

## A mistake that WordPress lets through

A REST route, written in a hurry by you or by an agent. It works, and it is **public**: nobody said who may call it. WordPress only logs a notice, when debugging is on.

```php
register_rest_route( 'recipe-cards/v1', '/convert/(?P<grams>\d+)', array(
	'methods'  => 'GET',
	'callback' => 'recipe_cards_convert',
) );
```

In WordPressHx it does not build:

```haxe
routes: [Rest.get("/convert/{grams}", Kitchen.convert)]
```

```text
src/recipe/cards/Site.hx:37:4: wphx WPHX7202 [haxe-typing-and-plan]: `Rest.get` route `GET recipe-cards/v1/convert/{grams}` declares no permission.
  fix: Pass `Public` or `UserCan` as the second argument, such as `Rest.get("/convert/{grams}", UserCan(EditPosts), Kitchen.convert)`.
```

## Why not plain WordPress?

| The mistake | Plain PHP plus JavaScript | WordPressHx |
| --- | --- | --- |
| A misspelt core hook name | The callback never runs. No error. | Does not compile: the hook is a typed name, not a string |
| A REST route without a permission | Public, with a debug notice | Does not compile |
| The wrong escaper, or none | Looks right until the value is hostile | You call no escaper: each value is escaped for its place (text, attribute or URL) |
| `block.json`, the editor and PHP disagree about an attribute | The block can break or lose content | One class declares it for all three |
| A post that is not there | A warning or a fatal error for the visitor | Does not compile until the code handles it |
| An admin form without a nonce or capability check | Open to forged requests | wphx writes both checks |

Good tools catch a part of this: the WordPress Coding Standards report a missing escaper or nonce, and PHPStan at level 8 a post that may be null. None sees a misspelt hook name, an escaper that is wrong for its place, or `block.json` against the editor and the PHP. WordPressHx checks those seams, and still runs both tools on the PHP it generates ([full comparison](docs/why-wordpresshx.md)).

## A whole plugin, declared once

```haxe
// A recipe is a post type. Each field is a custom field, with its type and default.
@:structInit final class Recipe {
	@:label("Cooking time in minutes") public final minutes = 30;
	@:label("Vegetarian") public final vegetarian = false;
}

WordPress.plugin({
	postTypes: [PostTypes.of(Recipe, {urlSlug: "recipes", hasArchive: true})],
	hooks: [Hook.filter(Hooks.theTitle, Kitchen.labelRecipe)],
	routes: [Rest.get("/recipes/{id}", Public, Kitchen.recipe)],
	settings: [SettingsPage.of(CardSettings)],
	blocks: [
		Blocks.dynamicBlock(Card, {title: "Recipe card", category: Widgets, edit: CardEditor.edit, load: BlockRecipes.chosen, render: RecipeCard.render})
	],
	editor: [Editor.metaPanel(Recipe, {title: "Recipe details"})]
});

// The card on the page. Every value is escaped for you.
return <article class="recipe-card">
	<h2><a href={recipe.link}>{recipe.dish}</a></h2>
	<if {recipe.vegetarian}><p>{tr("Vegetarian")}</p></if>
</article>;
```

| The card that `render` writes on the page | The settings page that `CardSettings` declares |
| --- | --- |
| <img src="docs/assets/recipe-card-public.png" alt="A published post with the card: Lemon ricotta pancakes, Breakfast, Ready in 35 minutes, Serves 2 people, Vegetarian, From the Lemon Table kitchen."> | <img src="docs/assets/recipe-cards-settings.png" alt="The Recipe Cards settings page in wp-admin, with a Card footer text field, a Show cooking time checkbox and a Save Changes button."> |

The card has no style of its own: the font is the default theme's, and the border is a WordPress Group block around it. Its last line comes from the settings page.

A shortened [Recipe Cards](examples/first-vertical/README.md), the example plugin. CI installs its ZIP in a real WordPress 7.0, uses it over HTTP and in the block editor, and deletes it again.

## A loop that an agent can run alone

AI agents write plausible WordPress code fast. The hard part is to know that it still fits together after the tenth change. Plain WordPress answers in a browser, or not at all. Here the compiler answers:

```text
write Haxe  ->  wphx check --json  ->  code, place, fix  ->  repair  ->  wphx build  ->  plugin ZIP
```

```json
{"code": "WPHX7202",
 "problem": "`Rest.get` route `GET recipe-cards/v1/convert/{grams}` declares no permission.",
 "fix": "Pass `Public` or `UserCan` as the second argument, such as ...",
 "source": {"path": "src/recipe/cards/Site.hx", "line": 37, "column": 4, "endLine": 37, "endColumn": 49}}
```

- **Your agent starts with the rules.** A new project has an `AGENTS.md` that teaches your agent the commands, the API and the limits. Our tests compile every example in it.
- **Errors made to be acted on.** More than 300 mistakes have [their own code and fix](packages/cli/README.md#codes-of-the-compile-time-checks). No WordPress site has to run to find them.
- **The unsafe shortcut does not compile.** A route without a permission, a plain string as HTML or as a link, a filter that returns the wrong type. A public route has to say `Public`, a word that a reviewer can search for.
- **Less to write and keep in step.** In the one plugin we measured, the Haxe source is [about 0.7 times the size](benchmarks/README.md) of its hand-written twin, and 0.4 times for the settings page.
- **Output you can review.** The generated PHP registers with ordinary `add_filter` and `register_rest_route` calls. Two builds of the same source give the same bytes.

Not claimed: we have not measured agents with WordPressHx against agents with plain PHP, so we claim the checks, not a success rate. A clean build of that measured plugin takes about 29 seconds, and a rebuild after an edit 4 to 6. Hand-written templates and PHP functions that you declare yourself stay outside the checks.

## What you can build today

| | |
| --- | --- |
| **Plugins** | Typed hooks (contracts for 1,494 core hooks, made from core's documentation), REST routes, settings pages, admin pages with forms, notices |
| **Blocks** | Static and dynamic blocks, blocks inside blocks, styles, variations, sidebars, data stores |
| **Content** | Custom post types, post meta and taxonomies from classes; typed reads and writes of posts |
| **Themes** | [Classic themes](docs/themes.md): templates, menus, custom logo, featured images |
| **Tools** | Translations, activation and uninstall, a local site that rebuilds on save (`wphx dev`, plugins only), tests without WordPress (`wphx test`) |

Not there yet: block themes, complete sites, and any WordPress version but 7.0. [What works today](docs/what-works.md) has every capability with its check, and [every limit](docs/what-works.md#not-yet).

## Quick start

You need Linux or macOS, Node 22 (22.17 or later), 24 (24.11 or later) or 26, PHP 8, Python 3, curl, Git, and Docker for the local site. Then:

```bash
npm install --global lix@15.12.4 && lix install haxe 4.3.7 --global

git clone https://github.com/fullofcaffeine/wordpresshx.git
cd wordpresshx
npm --prefix packages/cli run build   # builds the wphx command
(cd packages/cli && npm link)         # puts wphx on your PATH

cd examples/first-vertical
wphx build                            # writes dist/recipe-cards.zip
npm test                              # runs the plugin's tests, without WordPress
wphx dev                              # opens a local WordPress 7.0 with the plugin active
```

It takes about two minutes, plus the first Docker download. `wphx new plugin my-plugin` and `wphx new theme my-theme` start your own. [The full quick start](docs/quick-start.md) explains each step.

## What it costs

- **A narrow reach into WordPress.** Plugin code reads and writes posts and its own post types, and reads its settings. For users, terms, options or any other WordPress function, you write the binding yourself.
- **A build step and a new language.** Your team and your tools have to learn Haxe, and a clean build takes about 29 seconds where a hand-written plugin needs 1.5.
- **A larger plugin.** The ZIP of the plugin we measured is 50 KB, and its hand-written twin 10 KB. Both make the same database queries, and request times show [no difference above one millisecond](benchmarks/costs.md).
- **A young project.** If your trouble is ordinary PHP type errors in an existing plugin, PHPStan helps you today.

## Where this can go

These are directions, not features. We checked each one against the code in [What the Haxe layer makes possible](docs/research/use-cases.md).

- **One rule for PHP and the browser**, with a test run on both that names the inputs where they differ.
- **React both ways:** npm components inside HXX, and React blocks ported by an agent and judged by the original's own behaviour.
- **Plugins that agents can use:** WordPress abilities made from typed REST routes.
- **WordPress and Next.js in one app:** staff work in wp-admin, customers in Next.js, and both share one set of types and rules.

## Learn more

- [Why WordPressHx](docs/why-wordpresshx.md): each problem before and after
- [Guide and reference](packages/cli/README.md): every declaration, command and error code
- [Recipe Cards](examples/first-vertical/README.md), a [data store](examples/todo-data-store-lab/README.md) and an [editor sidebar](examples/editor-sidebar): complete examples
- [Direction and architecture](docs/architecture/overview.md) · [All documentation](docs/README.md) · [Release status](docs/release/README.md)
- [Contributing](CONTRIBUTING.md) · [Governance](GOVERNANCE.md) · [Security](SECURITY.md) · [Support](SUPPORT.md)

## Licence

WordPressHx is free software under the [GNU General Public License](LICENSE), version 2 or any later version (GPL-2.0-or-later). [Licensing](LICENSES/README.md) names the work of others in it and what is open before a first package. For what you build with it, see [the licence of what `wphx` generates](LICENSES/GENERATED_OUTPUT.md).
