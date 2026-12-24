# WordPressHx

**Build WordPress plugins, blocks and themes in one typed language. The compiler catches the mistakes that WordPress stays silent about, whether you made them or your AI agent did.**

You write [Haxe](https://haxe.org), with HTML-like markup built in. `wphx build` gives you an ordinary plugin ZIP: plain PHP, JavaScript and `block.json` that installs like any other. The server needs no Haxe and no Node. WordPress itself is not forked, patched or replaced.

[Quick start](#quick-start) · [What works today](docs/what-works.md) · [Why WordPressHx](docs/why-wordpresshx.md) · [Documentation](docs/README.md)

> **Pre-release.** It works end to end in WordPress 7.0, the only version tested, and is ready to try. It is not ready for a site that must ship: no package is published yet.

## A mistake that WordPress would let through

Your agent adds a REST route and forgets who may call it. In PHP, that route is **public**, and WordPress only logs a notice, when debugging is on. Here, it does not compile:

```haxe
routes: [Rest.get("/convert/{grams}", Kitchen.convert)]
```

```text
src/recipe/cards/Site.hx:8: characters 12-57 : WPHX7202: `Rest.get` route `GET recipe-cards/v1/convert/{grams}`
declares no permission. Fix: Pass `Public` or `UserCan` as the second argument, such as
`Rest.get("/convert/{grams}", UserCan(EditPosts), Kitchen.convert)`.
```

The error has a stable code, the exact place and the fix. That is enough for a person, and it is what an agent needs to repair its own work.

## Why not plain WordPress?

Plain WordPress connects PHP, JavaScript and JSON through strings. Many mistakes raise no error, and show up later on a live site.

| The mistake | PHP plus JavaScript | WordPressHx |
| --- | --- | --- |
| A misspelt hook name | The callback never runs. No error. | Compile error: "no field theTitel (Suggestion: theTitle)" |
| A REST route without a permission | Public | Compile error |
| A value printed without escaping | A security hole | Escaped for the place where it stands: text, attribute or URL |
| `block.json`, the editor and PHP disagree about an attribute | The block breaks or loses content | One class declares it for all three |
| A post that is not there | A warning or a fatal error for the visitor | Compile error, until the code handles it |
| An admin form without a nonce or capability check | Open to forged requests | wphx writes both checks |

PHPStan, linters and TypeScript each see one side of this. WordPressHx checks the seams between them, and still runs PHPStan and the WordPress Coding Standards on the PHP it generates. [Why WordPressHx](docs/why-wordpresshx.md) compares them fairly.

## Built for AI engineering

AI agents write plausible WordPress code fast. The hard part is knowing whether it still fits together after the tenth change: the hook, the route, the permission, `block.json`, the editor and the PHP. Plain WordPress answers in a browser, or not at all. WordPressHx answers in a loop that an agent can run by itself:

```text
write Haxe  ->  wphx check --json  ->  code, file, line, column, fix  ->  repair  ->  wphx build  ->  plugin ZIP
```

- **Errors made to be acted on.** More than 300 mistakes have [their own code and fix](packages/cli/README.md#codes-of-the-compile-time-checks), as JSON for tools and as text for people. No WordPress site has to run to find them.
- **The unsafe shortcut does not compile.** A route without a permission, a plain string as HTML or as a link, a filter that returns the wrong type: an agent in a hurry cannot leave them behind for your review. A public route has to say `Public`, a word you can search for.
- **Less to write and keep in step.** One declaration gives the PHP registration, `block.json`, REST schema and permission checks. In the one plugin we measured, Haxe needs [about 0.7 times the code](benchmarks/README.md) of its hand-written twin, and 0.4 times for the settings page.
- **Output you can review.** The generated WordPress code is readable PHP with ordinary `add_filter` and `register_rest_route` calls. Two builds of the same source give the same bytes, so a diff shows what the agent changed.

We have not yet measured agents with WordPressHx against agents with plain PHP. That trial is planned, and until then we claim the checks, not a success rate. Hand-written templates and PHP functions that you declare yourself stay outside the checks.

## A whole plugin, declared once

```haxe
WordPress.plugin({
	hooks: [Hook.filter(Hooks.theTitle, Kitchen.labelRecipe)],
	routes: [Rest.get("/convert/{grams}", Public, Kitchen.convert)],
	settings: [SettingsPage.of(CardSettings)],
	blocks: [
		Blocks.dynamicBlock(Recipe, {title: "Recipe card", category: Widgets, edit: RecipeEditor.edit, render: RecipeCard.render})
	]
});

// The route's handler. `{grams}` in the path is this parameter, already an Int.
public static function convert(grams:Int):Conversion {
	return {grams: grams, ounces: Math.round(grams / GRAMS_PER_OUNCE)};
}

// The block on the page. Every value is escaped for you.
public static function render(recipe:Recipe):ServerMarkup {
	return <article class="recipe-card" data-dish={recipe.dish}>
		<h2>{recipe.dish}</h2>
		<if {recipe.vegetarian}><p>{tr("Vegetarian")}</p></if>
	</article>;
}
```

This is a shortened [Recipe Cards](examples/first-vertical/README.md), the example plugin. CI installs its ZIP in a real WordPress 7.0, uses it over HTTP and in the block editor, and deletes it again.

## What you can build today

| | |
| --- | --- |
| **Plugins** | Typed hooks (1,494 WordPress core hooks), REST routes, settings pages, admin pages with forms, notices |
| **Blocks** | Static and dynamic blocks, blocks inside blocks, styles, variations, sidebars, data stores |
| **Content** | Custom post types, post meta and taxonomies from classes; typed reads and writes of posts |
| **Themes** | [Classic themes](docs/themes.md): templates, menus, custom logo, featured images |
| **Everywhere** | Translations, activation and uninstall, a local site with reload (`wphx dev`), tests without WordPress (`wphx test`) |

Not there yet: block themes, complete sites, and any WordPress version but 7.0. [What works today](docs/what-works.md) has every capability with its check, and [every limit](docs/what-works.md#not-yet).

## Quick start

You need Linux or macOS, Node 22.17 or later (22.x, 24.x or 26.x), PHP 8, Python 3, curl, Git, and Docker for the local site. Then:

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

It takes about two minutes, plus the first Docker download. `wphx new plugin my-plugin` and `wphx new theme my-theme` start your own. [The full quick start](docs/quick-start.md) explains each step and the exact versions.

## What it costs

- **A build step and a new language.** Haxe reads much like TypeScript, but your team and your tools have to learn it.
- **A larger plugin.** The Recipe Cards ZIP is 50 KB, and its hand-written twin 10 KB. Both make the same number of database queries, and request times show [no difference above one millisecond](benchmarks/costs.md).
- **A young project.** If your trouble is ordinary PHP type errors in an existing plugin, PHPStan helps you today.

## Where this can go

These are directions, not features. We checked each one against the code in [What the Haxe layer makes possible](docs/research/use-cases.md).

- **One rule for PHP and the browser**, with a test that names any input on which the two differ.
- **React both ways:** npm components inside HXX, and React blocks ported by an agent and judged by the original's own behaviour.
- **Plugins that agents can use:** WordPress abilities made from typed REST routes.
- **WordPress and Next.js in one app:** staff work in wp-admin, customers in Next.js, and both share one set of types and rules.

## Learn more

- [Why WordPressHx](docs/why-wordpresshx.md): each problem before and after, and the comparison with PHPStan and TypeScript
- [Guide and reference](packages/cli/README.md): every declaration, command and error code
- [Recipe Cards](examples/first-vertical/README.md), a [data store](examples/todo-data-store-lab/README.md) and an [editor sidebar](examples/editor-sidebar): complete examples
- [Direction and architecture](docs/architecture/overview.md): where this is going, and how it is built
- [Contributing](CONTRIBUTING.md) · [Governance](GOVERNANCE.md) · [Security](SECURITY.md) · [Support](SUPPORT.md) · [Release status](docs/release/README.md)

There is no licence for public distribution yet; the [review](LICENSES/README.md) is open.
