<h1>
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/logo-dark.svg">
    <img src="docs/assets/logo-light.svg" alt="WordPressHx" width="420">
  </picture>
</h1>

## Give your AI agent a compiler for WordPress

**WordPressHx is built to be the way to write WordPress with AI agents. Your agent writes less code, the compiler stops mistakes that WordPress lets through and says how to fix each one, and you review one short, typed source instead of PHP, JavaScript and JSON that must agree.**

In the plugin that we wrote both ways, the code is [1,771 model tokens instead of 3,979](#fewer-tokens-and-code-that-you-want-to-read).

You or your agent write a plugin, a block or a classic theme once, in [Haxe](https://haxe.org): a typed language with a syntax close to TypeScript, and with HTML-like markup built in. `wphx build` turns it into an ordinary plugin ZIP: plain PHP, JavaScript and `block.json` that installs like any other. The server needs no Haxe and no Node. WordPress itself is not forked, patched or replaced.

> **Pre-release, to evaluate only.** The example plugin is checked end to end in WordPress 7.0 and in 7.2, the current release; all other checks run in 7.0 only. No package is published, so do not ship with it.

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

## A loop that your agent can run alone

AI agents write plausible WordPress code fast. The hard part is to know that it still fits together after the tenth change. Plain WordPress answers when the code runs, and for some mistakes it never answers. Here the compiler answers first:

```text
write Haxe  ->  wphx check --json  ->  code, place, fix  ->  repair  ->  wphx build  ->  plugin ZIP
```

```json
{"code": "WPHX7202",
 "problem": "`Rest.get` route `GET recipe-cards/v1/convert/{grams}` declares no permission.",
 "remediations": ["Pass `Public` or `UserCan` as the second argument, such as ..."],
 "source": {"path": "src/recipe/cards/Site.hx", "line": 37, "column": 4, "endLine": 37, "endColumn": 49}}
```

- **Your agent starts with the rules.** A new project has a short `AGENTS.md` with the commands and the rules, and a guide with one page for each kind of code. Our tests compile every example in it.
- **Errors made to be acted on.** More than 350 mistakes have [their own code and fix](packages/cli/README.md#codes-of-the-compile-time-checks). No WordPress site has to run to find them.
- **The unsafe shortcut does not compile.** A route without a permission, a plain string as HTML or as a link, a filter that returns the wrong type. A public route has to say `Public`, a word that a reviewer can search for.
- **Output you can review.** The generated PHP registers with ordinary `add_filter` and `register_rest_route` calls. Two builds of the same source give the same bytes.

## Fewer tokens, and code that you want to read

This is a settings page with a text field and a checkbox, with labels, defaults, saving, the permission check and the cleanup on uninstall:

```haxe
@:structInit final class CardSettings {
	@:label("Card footer") public final footer = "Cooked with Recipe Cards";
	@:label("Show cooking time") public final showTime = true;
}
```

One line in the plugin's declaration adds it: `settings: [SettingsPage.of(CardSettings)]`. A third setting is one more field. In PHP it is four places: `register_setting`, `add_settings_field`, a function that prints the input, and the option's name in `uninstall.php`.

We wrote one plugin both ways and counted what a language model reads:

| Model tokens | WordPressHx | PHP, JavaScript and JSON |
| --- | ---: | ---: |
| Settings page, with a cleaning rule and an intro | 232 | 901 |
| REST routes that read posts | 174 | 862 |
| Other REST routes | 186 | 551 |
| Recipe card block | 552 | 882 |
| **All code of the plugin, without comments and configuration files** | **1,771** | **3,979** |
| **All code, with its comments** | **2,947** | **5,035** |

Your agent also reads the `AGENTS.md` of the project, about 1,200 tokens once per session, and a page of the guide for each kind of code that it writes, 329 to 1,516 tokens. All of it together is about 6,300 tokens. On a plugin this small, that pays back at the fourth full read, and the guide does not grow with your plugin. An agent on plain WordPress reads instructions too: WordPress's own [agent skills](https://github.com/WordPress/agent-skills) for the same kind of work are about 4,500 tokens, before their reference files. This is one small plugin and one tokenizer. The configuration file is larger with WordPressHx, 354 tokens against 237. [How we counted](benchmarks/README.md#what-a-language-model-reads): a script repeats the count of the code; we counted the instructions once, by hand.

## Why not plain WordPress?

| The mistake | Plain PHP plus JavaScript | WordPressHx |
| --- | --- | --- |
| A misspelt core hook name | The callback never runs. No error. | Does not compile: 1,494 core hooks are typed names. You declare another hook once, by its name |
| A REST route without a permission | Public, with a debug notice | Does not compile |
| The wrong escaper, or none | Looks right until the value is hostile | You call no escaper: each value is escaped for its place (text, attribute or URL) |
| `block.json`, the editor and PHP disagree about an attribute | The block can break or lose content | One class declares it for all three |
| A post that is not there | A warning or a fatal error for the visitor | Does not compile until the code handles it |
| An admin form without a nonce or capability check | Open to forged requests | wphx writes both checks |

Good tools catch a part of this: the WordPress Coding Standards report a missing escaper or nonce, and PHPStan at level 8 a post that may be null. We know of no check in them for a misspelt hook name, an escaper that is wrong for its place, or `block.json` against the editor and the PHP; we have not run them on these mistakes. WordPressHx checks those seams, and still runs both tools on the PHP it generates, PHPStan at lower levels: 6 for the readable adapters and markup, 0 for your compiled functions ([full comparison](docs/why-wordpresshx.md)).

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

This is a shortened [Recipe Cards](examples/first-vertical/README.md), the example plugin. CI installs its ZIP in a real WordPress 7.0, uses it over HTTP and in the block editor, and deletes it again.

## Quick start

You need Linux or macOS, Node 22 (22.17 or later), 24 (24.11 or later) or 26 (26.1 or later), PHP 8, Python 3, curl, Git, and Docker for the local site. Then:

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

## What you can build today

| | |
| --- | --- |
| **Plugins** | Typed hooks (contracts for 1,494 core hooks, made from core's documentation), REST routes, settings pages, admin pages with forms, notices |
| **Blocks** | Static and dynamic blocks, [typed enum attributes for static blocks](packages/gutenberg/README.md#closed-sets-and-enum-attributes), [per-block view scripts](packages/cli/README.md#dynamic-blocks), blocks inside blocks, styles, variations, sidebars, data stores |
| **Content** | Custom post types, post meta and taxonomies from classes; typed reads and writes of posts |
| **Themes** | [Classic themes](docs/themes.md): templates, menus, custom logo, featured images |
| **Tools** | Translations, activation and uninstall, a local site that rebuilds on save (`wphx dev`, plugins only), tests without WordPress (`wphx test`) |

Not there yet: block themes, complete sites, and any WordPress version but 7.0. [What works today](docs/what-works.md) has every capability with its check, and [every limit](docs/what-works.md#not-yet).

## What it costs

- **We have not raced agents yet.** We measured the size of the code and tested the checks. We have not measured whether an agent finishes sooner, or gets more right, than with plain PHP and good tools. That comparison is the first work after the release candidate.
- **A build step.** A clean build of the plugin that we wrote both ways takes about 29 seconds, and a rebuild after an edit 4 to 6. Its hand-written twin needs 1.5 seconds and 0.1.
- **A language to learn.** Your team learns Haxe, and AI models have seen less of it than of PHP. The guide and the compiler's fixes are our answer; the comparison will show whether it is enough.
- **A narrow reach into WordPress.** Plugin code reads and writes posts and its own post types, and reads its settings. For users, terms, options or any other WordPress function, you or your agent declare the PHP function in Haxe first, and the guide shows how. The compiler trusts such a declaration: whether it is right, and hand-written templates, stay outside the checks.
- **A larger plugin.** The ZIP of that plugin is 50 KB, and its twin's 10 KB. Both make the same database queries. In one measured run, no difference in request time stood out from [about one millisecond of noise](benchmarks/costs.md).
- **A young project.** If your trouble is ordinary PHP type errors in an existing plugin, PHPStan helps you today.

Where this can go, each idea checked against the code: [What the Haxe layer makes possible](docs/research/use-cases.md).

## Learn more

- [Why WordPressHx](docs/why-wordpresshx.md): each problem before and after
- [Guide and reference](packages/cli/README.md): every declaration, command and error code
- [Recipe Cards](examples/first-vertical/README.md), a [data store](examples/todo-data-store-lab/README.md) and an [editor sidebar](examples/editor-sidebar): complete examples
- [Direction and architecture](docs/architecture/overview.md) · [All documentation](docs/README.md) · [Release status](docs/release/README.md)
- [Contributing](CONTRIBUTING.md) · [Governance](GOVERNANCE.md) · [Security](SECURITY.md) · [Support](SUPPORT.md)

## Licence

WordPressHx is free software under the [GNU General Public License](LICENSE), version 2 or any later version (GPL-2.0-or-later). [Licensing](LICENSES/README.md) names the work of others in it and what is open before a first package. For what you build with it, see [the licence of what `wphx` generates](LICENSES/GENERATED_OUTPUT.md).
