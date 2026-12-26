# Why WordPressHx

WordPressHx lets you write an ordinary WordPress plugin in one typed language, [Haxe](https://haxe.org), and its inline markup, HXX. The `wphx` command compiles that source into the plain PHP, JavaScript and `block.json` that WordPress and Gutenberg already run. WordPress is not replaced, forked or patched.

This page is for a WordPress developer who has not used Haxe. It shows the mistakes that PHP plus JavaScript lets through, what the same code looks like in Haxe, why Haxe was chosen, and what it costs today.

**How to read the claims.** WordPressHx is pre-release. Each statement about current behavior names the test or source file that shows it; run a named script from the repository root to check it yourself. Planned work says "planned" or "direction" and names its task in the project's Beads tracker (`bd show <id>`). A separate page lists [what works today](what-works.md#what-works-today) and [what does not yet](what-works.md#not-yet).

The examples come from [Recipe Cards](../examples/first-vertical/README.md), the one plugin that is checked end to end. `bash scripts/examples/test-first-vertical.sh` builds it, installs its ZIP in a fresh WordPress 7.0 site, and uses every part of it over HTTP and in the block editor.

## 1. What goes wrong in PHP plus JavaScript

WordPress connects a plugin to itself with strings and arrays. That keeps WordPress flexible, and it means WordPress cannot tell a mistake from an intention. Each case below loads without an error; the mistake shows only when the code runs, or never.

### Hooks are named by strings

```php
add_filter( 'the_tilte', 'recipe_cards_label' );            // misspelt hook: never runs, no error

add_filter( 'the_title', 'recipe_cards_badge', 10, 2 );
function recipe_cards_badge( string $title, string $post_id ) { /* ... */ }
// WordPress passes the post ID as an integer; PHP converts it to a string
// without a notice, so the wrong type goes unseen
```

The hook name, the number of arguments and their types are a convention between your code and WordPress Core. PHP does not check it until the hook fires. PHPStan's WordPress extension catches a wrong argument count, but not the hook name or the types WordPress passes.

### Errors show at run time, or never

```php
function recipe_cards_convert( WP_REST_Request $request ) {
	$grams = (int) $request['gram'];   // the route captures "grams": this is always 0
	return array( 'grams' => $grams, 'ounces' => (int) round( $grams / 28.349523125 ) );
}
```

The route answers 200 with a wrong number. Many WordPress mistakes report themselves through `_doing_it_wrong()` or a PHP warning. `_doing_it_wrong()` notices appear only with `WP_DEBUG` on, and PHP warnings usually go to a server log.

### A REST route can ship without a permission check

```php
register_rest_route( 'recipe-cards/v1', '/kitchen', array(
	'methods'  => 'GET',
	'callback' => 'recipe_cards_status',
	// no permission_callback
) );
```

Since WordPress 5.5 this calls `_doing_it_wrong()`, and the route is still registered as public. With `WP_DEBUG` off, nobody sees the notice.

### Escaping is done by hand, at every output

```php
function recipe_cards_render( $attributes ) {
	return '<article class="recipe-card" data-dish="' . $attributes['dish'] . '">'
		. '<h3>' . $attributes['dish'] . '</h3></article>';
}
```

Both uses of `dish` need an escaper, and not the same one: `esc_attr` in the attribute, `esc_html` in the text, `esc_url` for a link. A forgotten or wrong escaper still renders correctly for ordinary input, so tests with ordinary input pass.

### One block is declared three times

A dynamic block's attributes appear in `block.json`, in the editor script that reads and sets them, and in the PHP render callback:

```json
"attributes": { "dish": { "type": "string", "default": "Untitled dish" },
                "minutes": { "type": "integer", "default": 30 } }
```

```js
setAttributes( { minutes: attributes.minutes + 5 } );
```

```php
'<p>Ready in ' . (int) $attributes['minutes'] . ' minutes</p>'
```

Three files in three languages share those names and types. Rename `minutes` in one of them and the others still load; the block shows a default, or PHP logs an "Undefined array key" warning.

### The Settings API repeats each name

A settings page needs `add_options_page`, `register_setting`, a section, `add_settings_field`, a field callback that prints the input, and a form with `settings_fields` and `submit_button`. The option name is written in the registration, in the field, in the input's `name` and in each `get_option`. The settings group is written in `register_setting` and in `settings_fields`. If two of those differ, the page still loads; on save, a wrong input name overwrites the option with an empty value, and a wrong group skips the field or stops with an error.

### Two languages share no types

PHP builds a REST answer as an array. The JavaScript that reads it has its own idea of the fields. The same is true of block attributes. Each side can be correct on its own while the two disagree.

### PHPStan and TypeScript each cover half

PHPStan or Psalm check the PHP. TypeScript checks the browser code. Each stops at its own language, and no common tool checks that `block.json`, the editor script and the PHP render callback agree. Most of the mistakes above live in places like that, where two languages or a language and a WordPress convention meet.

## 2. What the same code looks like in WordPressHx

Recipe Cards declares its post type, hooks, routes and settings page in one call, in [`Site.hx`](../examples/first-vertical/src/recipe/cards/Site.hx):

```haxe
WordPress.plugin({
	postTypes: [PostTypes.of(Recipe, {/* its addresses and its place in the menu */})],
	hooks: [
		Hook.filter(Hooks.theTitle, Kitchen.labelRecipe),
		Hook.filter(CoreHooks.enterTitleHere, Kitchen.askForDish)
	],
	routes: [
		Rest.get("/convert/{grams}", Public, Kitchen.convert),
		Rest.get("/recipes/{id}", Public, Kitchen.recipe),
		Rest.patch("/recipes/{id}", UserCan(EditPosts), Kitchen.correct)
	],
	settings: [/* shown below */]
});
```

`WordPress.plugin` runs while the compiler runs. It reads this declaration and the methods it names, reports mistakes at the line that causes them, and hands `wphx build` what it needs to write the plugin's PHP.

The hook, route and settings errors quoted below are the exact text `packages/cli/scripts/test-project-api.py` expects. It compiles one small wrong program for each and checks the message, the file, the line and the marked source text. CI runs it through `scripts/scaffold/test-production.sh`.

### Hooks are typed references

`Hooks.theTitle` is a value whose type says what WordPress passes: `(title:String, postId:Int) -> String`. There is no hook name to misspell, and a string is refused:

```text
WPHX7104: `Hook.filter` names its hook with `"the_title"`, not with a hook field. Fix: Replace `"the_title"` with `Hooks.theTitle`.
```

A callback whose second parameter is a `String`:

```text
WPHX7036: `Hook.filter` callback `negative.WrongArgumentType.decorate` parameter `postId` has type `String`, but `the_title` passes `postId:Int` at position 2. Fix: Change the type of `postId` to `Int`.
```

A filter that returns the wrong type, an action that returns a value, a callback with too many parameters and a duplicate registration are compile errors in the same way.

The five hook contracts were reviewed against WordPress 7.0's calls. Themes and other plugins can call the same hooks differently, so the generated callback also checks at run time. If a theme calls `apply_filters( 'the_title', $title )` without the post ID, a callback that takes `(title, postId)` is skipped: the adapter returns the title unchanged and reports through `_doing_it_wrong()`. `scripts/scaffold/test-plugin-private-wordpress.sh` checks this, and the report, in WordPress 7.0. Your Haxe method never receives a value of the wrong type.

The other WordPress 7.0 core hooks have contracts in `CoreHooks`, generated from WordPress's own docblocks: `CoreHooks.theContent` is `(content:String) -> String`, and `CoreHooks.savePost` is `(postId:Int, post:HookPost, update:Bool) -> Void`, of which a callback takes the first ones that it needs. A `HookPost` has the values of the `WP_Post` that WordPress passed. A contract stops at the first argument whose documented type is not exactly `string`, `int`, `bool` or `WP_Post`. Contracts are core's docblocks, narrowed where core was seen or read to pass another type. Core passes many documented `int` arguments, such as database IDs and option values, as strings, so an `Int` argument accepts the canonical decimal string of an int (`'42'`, not `'042'` or `'4.2'`), and your Haxe method gets the int. A runtime recorder checked part of the 1,202 typed contracts on one single-site install, with the same rule; the rest are unverified. If core passes another type, your callback is skipped with a `_doing_it_wrong` report; declare the hook yourself to replace the contract. `scripts/wordpress-hooks/test.sh` runs the recorder, then a plugin on nine such contracts, and two hooks it declares itself, through WordPress 7.0's own `wp_insert_post()`, `wp_publish_post()`, `the_content()`, `wp_trim_excerpt()`, `comments_open()` and `get_the_title()`.

Any other hook, such as one of WooCommerce's or the plugin's own, is declared once with its contract as the field's type:

```haxe
public static final orderPaid:ActionHook<(orderId:Int) -> Void> = Hook.declareAction("woocommerce_payment_complete");
```

Callbacks registered on `orderPaid` get the same checks, against what the declaration says the hook passes rather than what WordPress was checked to pass. The compiler checks the declaration itself (the name's alphabet, `String`, `Int` or `Bool` arguments, a filter returning its first argument's type), but it cannot check the declaration against the PHP that fires the hook, so for these hooks the run-time check above is the only guard against a wrong contract. `scripts/scaffold/test-plugin-rest.py` fires a declared filter and action in WordPress 7.0 with matching and wrongly typed arguments.

The same declaration fires a hook of the plugin's own. In PHP, the code that offers a filter repeats its name and has to doubt what comes back, because any callback can return anything:

```php
$badge = apply_filters( 'my_shop_badge', 'New', $count );
$badge = is_string( $badge ) ? $badge : 'New';
```

```haxe
final badge = Shop.badge.apply("New", count);
```

The arguments and the result have the types of the contract, so `apply("New", "3")` does not compile. A callback that returns another type, or forgets to return, leaves `"New"` and is reported through `_doing_it_wrong()`. The generated PHP is an ordinary `apply_filters` call with the literal name, so any PHP plugin can listen. `scripts/scaffold/test-plugin-rest.py` checks this in WordPress 7.0 with a PHP plugin written by hand.

Limit today: five hooks reviewed against every caller, the rest of the core hooks from docblocks; no contract can take an object argument, so 804 core filters have none. A filter of another plugin declared by mistake with `Hook.declareAction` compiles, and because WordPress runs actions and filters alike, its action adapter makes `apply_filters` return null; core hooks declared as the wrong kind are refused. See [Direction](#6-direction).

### A route handler takes typed parameters

```haxe
public static function convert(grams:Int):Conversion {
	return {grams: grams, ounces: Units.ounces(grams)};
}
```

The handler does not read a request array. The route's path, `"/convert/{grams}"`, names the value `grams`, and it must name a parameter of the handler, so the `gram` mistake from section 1 does not compile. In the test's version of that mistake the path names `{slug}` and the handler takes only `id`, and the compiler prints the file, the line and the columns of the path:

```text
src/negative/RouteUnknownPathValue.hx:7: characters 21-41 : WPHX7217: `Rest.get` path `/todos/{id}/{slug}` names `{slug}`, but `Rest.get` handler `negative.NegativeTodos.show` takes no parameter `slug`. Fix: Add the parameter `slug:String` to `negative.NegativeTodos.show`.
```

A handler parameter that the path does not name fails the same way, at the handler. The parameter's type gives the pattern that WordPress matches, `\d+` for an `Int`, so no regular expression is written by hand; `{name:pattern}` gives another one where a path needs it. The namespace, `recipe-cards/v1`, is the plugin slug and `/v1` unless the plugin sets `restNamespace`.

The return type `Conversion` is a record of typed fields. An answer may also be an `Array`, hold nested records and arrays, and use enum abstracts over `String` or `Int`, so a route returns a `wordpresshx.api.Post` or an `Array<Post>` directly. The build refuses a value type it cannot encode as JSON, and the generated adapter checks every value inside the answer, at every depth, before WordPress sends it.

The generated PHP declares `grams` to WordPress as an integer argument and checks it again before it calls `convert`. In WordPress 7.0, `convert/250` answers `{"grams":250,"ounces":9}`, `convert/flour` is a 404, and a number above Haxe's 32-bit `Int` range is a 400 (`scripts/examples/test-first-vertical.py`).

### A route without a permission does not compile

```text
WPHX7202: `Rest.get` route `GET hook-tracer/v1/todos/{id}` declares no permission. Fix: Pass `Public` or `UserCan` as the second argument, such as `Rest.get("/todos/{id}", UserCan(EditPosts), NegativeTodos.show)`.
```

A public route is still possible. You have to write `Public`, so it is a decision that a reviewer can see. The build then writes the `permission_callback` itself: `__return_true` for `Public`, and a `current_user_can` check for `UserCan`. `Capability` is one closed type of reviewed capabilities, such as `EditPosts`, shared with settings pages, so a misspelt capability does not compile; `Capability.custom("manage_recipes")` names one that the type does not list. The expected PHP lines are written by hand in `scripts/scaffold/test-plugin-rest.py`, which also calls the routes over HTTP as a visitor and as users with and without the capability.

### Markup is escaped by where a value appears

The front end of the Recipe card block, shortened from [`RecipeCard.hx`](../examples/first-vertical/src/recipe/cards/markup/RecipeCard.hx):

```haxe
return <article class="recipe-card">
	<h2 class="recipe-card__dish"><a href={recipe.link}>{recipe.dish}</a></h2>
	<p class="recipe-card__time">Ready in {recipe.minutes} minutes</p>
	<if {recipe.vegetarian}><p class="recipe-card__tag">Vegetarian</p></if>
</article>;
```

This is server HXX. It compiles to one PHP string expression in which each value goes through the WordPress escaper for its position. A test fixture's block compiles to this PHP, and `scripts/scaffold/test-plugin-dynamic-block.py` compares it with a copy reviewed by hand:

```php
/**
 * Takes each record parameter as an array of its fields.
 *
 * @param array{count: int, highlighted: bool, title: string} $card Read-only record.
 */
public static function render(array $card): string {
	return '<section class="typed-card" data-title="' . \esc_attr( $card['title'] ) . '"><h2>' . \esc_html( $card['title'] ) . '</h2><p>' . \esc_html( (string) $card['count'] ) . ' items</p>' . ( $card['highlighted'] ? '<strong>Featured</strong>' : '' ) . '</section>';
}
```

You do not choose the escaper, and there is no way to leave it out:

- text goes through `esc_html` and an attribute through `esc_attr`;
- a URL attribute accepts only a `ValidatedUrl`, which goes through `esc_url`. A `ValidatedUrl` comes from a URL literal (`Url.literal`), checked at compile time, or from a URL that WordPress makes, such as a theme's permalinks or the link to one of the plugin's admin screens, checked at run time. Both pass one rule, so `esc_url` and the browser cannot turn the URL into another kind of link, such as `//other.test/x`;
- a plain `String` in `href` does not compile: "WPXHXX2020 href on <a> is a URL position and accepts ValidatedUrl, found String";
- `<script>`, `onclick`, inline `style` and raw HTML attributes are compile errors;
- a function that hands markup to WordPress must return `ServerMarkup`, and a `String` cannot be turned into one.

`packages/hxx/scripts/test-server.sh` checks the compile errors and the generated PHP. `packages/hxx/scripts/test-server-wordpress.sh` renders hostile input in every position in WordPress 7.0. For Recipe Cards, a recipe named `<script>alert("latest")</script> & <img src=x onerror=alert(1)>` shows as text on the public pages and in the editor ([Recipe Cards README](../examples/first-vertical/README.md#what-is-checked-and-by-which-command), "What is checked", steps 3, 6 and 7).

The guarantee has a stated boundary: it holds for code the WordPressHx compiler compiles. A project's own compiler macros, or a library that replaces SDK modules, are outside it ([ADR-012](adr/012-output-context-safety.md)). Server HXX is also still small: text, integers, attributes, URLs written as literals, `<if>`, and `<for>` over a list of strings. In a plugin, a loader cannot return an `Array<String>` to markup yet; it returns a list of records ([What works today](what-works.md)).

### A block is declared once, and its attributes too

The block is one entry of `WordPress.plugin` in [`Site.hx`](../examples/first-vertical/src/recipe/cards/Site.hx), beside the hooks and routes:

```haxe
blocks: [
	Blocks.dynamicBlock(LatestRecipes, {
		title: "Latest recipes",
		category: Widgets,
		edit: LatestRecipesEditor.edit,
		load: BlockRecipes.newest,
		render: LatestRecipesList.render
	})
]
```

[`LatestRecipes.hx`](../examples/first-vertical/src/recipe/cards/LatestRecipes.hx) is the only place that lists the attributes, and its name gives the block's name, `recipe-cards/latest-recipes`:

```haxe
@:structInit final class LatestRecipes {
	public final count = 3;
}
```

Each initializer gives the attribute's type and its default: `count` is an `Int` with default `3`. The fields are `final`, so the edit view cannot change an attribute by assigning to it. An initializer that is neither a literal nor an inline constant, such as `10 * 3`, is a compile error at the initializer, and so is a field with no default, a private field, a method, or a field type that a stored attribute could not safely fill, such as `ServerMarkup`.

Three things use it:

- **`block.json`** is generated from it. The Recipe Cards build test compares the generated file with a hand-written copy (`scripts/examples/test-first-vertical-build.py`).
- **The editor view** receives `EditProps<LatestRecipes>`, so `attributes.count` is an `Int`, and `EditAttributes.set(props, {count: attributes.count + 1})` is checked field by field against the class. It compiles to WordPress's own `props.setAttributes({count: ...})`. A field the class does not have is compile error `WPX6102`, and a value of the wrong type, including `null`, is `WPX6103`; `packages/gutenberg/scripts/test-static-block.sh` checks both errors and the line and columns they report, with a static block's fixture.
- **The server render function** must take a `LatestRecipes` first, as one value, and then what the loader gives: the recipes that it read. In the test fixture, changing the render function to take an attribute instead stops the build at the `render:` line of `Site.hx` with "WPHX7408: `typed-cards/card` render function `typed.cards.markup.CardView.render` takes `(title:String)`, not the block's attributes class `Card` first. Fix: Change the parameters of `typed.cards.markup.CardView.render` to start with `card:Card`." (`scripts/scaffold/test-plugin-dynamic-block.py`).

Posts are not checked at compile time, so the generated `render_callback` checks each stored attribute's type. WordPress first replaces a value that fails the `block.json` schema with its default. For a value WordPress's own schema check lets through but that is not the declared type, the callback renders nothing and calls `_doing_it_wrong()`. `scripts/scaffold/test-plugin-blocks.py` checks in WordPress 7.0 that hostile attributes render escaped and mistyped ones render nothing.

### A settings page is one class

```haxe
@:structInit final class CardSettings {
	@:label("Card footer") public final footer = "Cooked with Recipe Cards";
	@:label("Show cooking time") public final showTime = true;
}

// In WordPress.plugin:
settings: [SettingsPage.of(CardSettings, {sanitize: {footer: Kitchen.cleanFooter}, intro: SettingsIntro.render})]
```

Each field is one option. Its name is the plugin's prefix and the field in snake case (`recipe_cards_footer`, `recipe_cards_show_time`), its type picks the input (`String` a text field, `Bool` a checkbox), and its initializer is the default. The page slug, the menu entry and the `manage_options` capability are derived too. Code that reads the settings takes the class as a parameter, after the values WordPress passes:

```haxe
public static function labelRecipe(title:String, postId:Int, settings:CardSettings):String
```

So `settings.footr` is Haxe's own "has no field" error where it is written, with completion in the IDE, instead of a `get_option( 'recipe_cards_footr' )` that quietly returns `false`. In PHP the option name and its default are written again wherever the option is read. The twin in the density benchmark writes each default three times, in `register_setting`, in the block's render file and in the `card` route. That shape follows the Plugin Handbook, but the author of the Haxe change chose it when the twin gained these reads, so it is the comparison's choice, not a measured habit of PHP authors; a PHP plugin can keep its defaults in one constant.

The build writes the WordPress Settings API calls: `add_options_page`, `register_setting` with the default and a generated sanitize callback (also for a setting without a Haxe sanitize method), `add_settings_field`, the form with `settings_fields` and `submit_button`, and inputs whose value goes through `esc_attr`. WordPress itself then enforces the capability and the nonce. One generated method per setting reads the option back: a stored value of the wrong PHP type reads as the default, so it never reaches Haxe code.

Unknown metadata on a field, a default that is not a constant, a type other than `String` or `Bool`, two fields that store one option, a field name that would not read back from its option, a sanitize method of the wrong type, and a callback that takes a settings class the plugin does not list are compile errors (`packages/cli/scripts/test-project-api.py`). For example:

```text
WPHX7314: Settings field `AcronymSettings.showURL` has two capitals in a row, which would give it the option `hook_tracer_show_u_r_l`. Fix: Rename `showURL` to `showUrl`.
```

`scripts/scaffold/test-plugin-settings.py` checks a settings page in WordPress 7.0 over HTTP: as an administrator and as a subscriber, with a valid and a forged nonce, with the defaults before any save, with a hostile stored value, and with values of another PHP type stored directly. `scripts/examples/test-first-vertical.sh` checks that Recipe Cards' card shows the saved footer, escaped, and that the card, the list and the recipe's title follow the "Show cooking time" box ([Recipe Cards README](../examples/first-vertical/README.md#what-is-checked-and-by-which-command), "What is checked", step 5). Limits today: text fields and checkboxes only, on a page under the Settings menu.

### Types cross the PHP and JavaScript line

Today this is true for block attributes: one Haxe class types the editor script, which runs in the browser, and the render function, which runs in PHP, and it produces `block.json` between them.

It is also true for REST routes that TypeScript code calls: `wphx build` writes a typed client from the same declaration ([Calling the routes from TypeScript](../packages/cli/README.md#calling-the-routes-from-typescript)). Haxe editor code names the handler itself: `Rest.use(Kitchen.recipe, {id: 7})`, as the edit view of Recipe Cards' card does ([Calling the routes from the block editor](../packages/cli/README.md#calling-the-routes-from-the-block-editor)). The same view corrects a recipe with `Rest.call(Kitchen.correct, {id: 7, minutes: 40})`: a field that the PHP handler does not take, or a text for the number, does not compile.

A rule can run on both sides too. Recipe Cards' `Units.ounces` answers the conversion route as PHP and writes the ingredient block's text as JavaScript, and `wphx test --targets interp,php,node` runs its tests on both.

### What about the size of the code?

This page makes no general claim that a WordPressHx plugin is shorter than its PHP and JavaScript equivalent: there is one measurement, of one small plugin. The [density benchmark](../benchmarks/README.md) compares Recipe Cards, as it was on 2026-12-25, with a twin in PHP and JavaScript that gives the same answers. The twin was written from the example's README and its WordPress checks, before its author opened the Haxe source; the answers of its three post routes, its settings reads (`wordpresshx-khj.1.6`), its blocks' `"className": false` (`wordpresshx-khj.1.73`), its vegetarian switch (`wordpresshx-sdk-plan.7.7`) and its edit views' `aria-live` attributes (`wordpresshx-sdk-095`) were later changed by the author of the Haxe change ([density benchmark](../benchmarks/README.md#how-the-twin-was-kept-independent)). The Haxe code needs 0.69 to 0.74 times the twin's code tokens, depending on whether the twin's PHP is in seven files or one, and 0.74 to 0.79 with the project configuration files; both sides translate their display text, on the server and in the card's edit view. Each lane has one `import.hx` that holds the imports of all its modules, so a markup or editor module has no import lines and names the plugin's own classes without importing them; that took the code ratio from 0.80–0.86 to 0.71–0.76, and the ratios count the two `import.hx` files as code shared by the whole plugin. Haxe's import lines now cost 100 tokens against the twin's 116 (67 with its PHP in one file). The gain is all import lines: without imports on either side the ratio is 0.69 to 0.72, about as before. The block that lists posts through a loader costs Haxe 1.02 times the twin's tokens, or 1.13 with an even share of those shared imports. Before REST answers could be lists and records the code ratio was 0.84 to 0.91, and before routes became one line each, 0.89 to 0.97. Haxe needs less for the settings page and its cleanup on uninstall (0.39 to 0.40, or 0.41 to 0.43 with its share of the shared imports), the REST routes (0.63 to 0.70) and the recipe card block (0.83 to 0.86, or 0.89 to 0.92 with an even share of the shared imports), and more for the action and filter. The three routes that read posts through the typed WordPress API need 0.40 to 0.44 times the twin's tokens: `Posts` applies the read rules that the twin writes by hand, a route sends a `Post` or an `Array<Post>` as it is, and the generated adapter writes the 404. The epic `wordpresshx-khj.1` tracks the work on density.

### What does the built plugin cost a site?

More than a hand-written one, in the one plugin measured. The ZIP of the benchmark's Recipe Cards is 49,652 bytes and its twin's 9,768, about five times as large: the plugin carries the part of Haxe's PHP library that its code needs. A public page without the plugin's blocks loads 12 of its PHP files against 8: compiled server HXX loads only when a request uses it, but every request runs the plugin's own Haxe callbacks (`wordpresshx-ef8e`). Both make the same number of database queries on each of the four requests measured, and neither adds a script or a style to a public page. [What Recipe Cards costs](../benchmarks/costs.md) has the tables, the request and build times, the causes and the limits of the comparison: one small plugin, WordPress 7.0 and PHP 8.4.

## 3. Why Haxe

Haxe is a statically typed, open-source language with a syntax close to TypeScript or ActionScript. It was chosen for five properties that this work needs together.

**It compiles to both PHP and JavaScript.** Haxe has had a PHP target and a JavaScript target for many years. One language can therefore describe a value on both sides of WordPress. In a WordPressHx plugin, your callbacks compile to PHP with Haxe's own PHP target, server HXX compiles to PHP with this project's compiler (reflaxe.php), and the editor code compiles with [Genes](https://github.com/fullofcaffeine/genes-ts) to TSX, which `@wordpress/scripts` bundles into `editor.js`. `wphx build` runs all three.

**Macros run your declarations at compile time.** A Haxe macro is ordinary Haxe code that the compiler runs on the typed program. `WordPress.plugin`, `Rest.get` and `Blocks.dynamicBlock` are macros. That is how a route can be compared with its handler's parameters, how an error can carry a WordPress-specific explanation at the right line, and how `block.json` and the PHP registration come from the same declaration without a hand-written `block.json` or a generator you run yourself. Every compile error quoted on this page comes from project code of this kind, running inside the Haxe compiler.

**Abstracts, enums and pattern matching make wrong values hard to build.** `ServerMarkup` is an abstract type over a string with no constructor and no conversion from `String`, so only the HXX compiler can make one. `ValidatedUrl` works the same way for URL attributes. `Permission` is an enum with two cases, `Public` and `Capability(name)`, so "no decision" is not a value. `Hooks.theTitle` carries its callback signature as a type parameter. `ServerMarkup` and `ValidatedUrl` are plain PHP strings at run time, as the generated `render` above shows.

**Types are inferred.** `final attributes = props.attributes;` needs no annotation, and neither does the `next` in `onChange={next -> ...}`. Typed code does not have to be annotated code.

**HXX is typed markup on both sides.** On the server, HXX compiles to escaped PHP strings as shown above. In the editor, the same syntax compiles to React elements for Gutenberg, with component props checked: [`CardEditor.hx`](../examples/first-vertical/src/recipe/cards/editor/CardEditor.hx) uses `<SelectControl>` from WordPress's own packages. A function's return type, `ServerMarkup` or `BrowserNode`, says which side it is for.

### Compared with the alternatives

| | Hook name and callback shape | Route parameters and permission | Escaping | Block attributes across `block.json`, editor and PHP |
| --- | --- | --- | --- | --- |
| **"Just be careful"** | review and run-time testing | review; a `WP_DEBUG` notice for a missing permission | review | review |
| **PHP with PHPStan or Psalm** | PHP types are checked; PHPStan's WordPress extension also checks a callback's parameter count against `accepted_args`, action return values and missing filter returns. A misspelt hook name is still a valid string, and the types WordPress passes are not checked | handler body is checked; the link between the path's groups and what the handler reads is not | type checks do not; Psalm taint analysis and PHPCS sniffs can flag missing escaping, not a wrong escaper for the position | PHP side only |
| **TypeScript plus PHP** | not applicable to PHP hooks | browser side only | JSX escapes text in the editor; PHP output is unchanged | editor side can be typed, sometimes from `block.json`; the PHP render is separate |
| **WordPressHx today** | compile error, against a WordPress 7.0 core contract (`CoreHooks`) or a contract the plugin declares | compile error | chosen by the compiler from the value's position | one declaration; mismatch is a compile error |

This comparison is about what each approach can check, and it is honest in the other direction too. PHPStan, Psalm, PHPCS and TypeScript are mature, cover all of WordPress, need no new language and work on the plugin you already have. WordPressHx covers a narrow set of capabilities today. If your pain is general PHP type errors, PHPStan solves that now. WordPressHx is aimed at the mistakes between PHP, JavaScript, `block.json` and WordPress's string conventions, which those tools mostly do not see.

WordPressHx also uses these tools instead of competing with them. Every `wphx build` runs a pinned PHP quality gate, which you do not configure, on the PHP it generated: PHPStan level 6 and the WordPress Coding Standards (WordPress-Extra, which includes the escaping and nonce sniffs) on the generated adapters and markup classes, and PHPStan level 0 with PHP-compatibility checks on the private runtime. The build does not publish if the gate fails (`packages/cli/README.md`, "Project commands"). `scripts/scaffold/test-plugin-production.py` checks the gate's report from a real build, and `scripts/php-quality/test-production.sh` shows the gate rejecting a syntax, formatting, WPCS or PHPStan failure.

## 4. Native output, not a new platform

WordPressHx needs no separate plugin or service in WordPress; each plugin carries the Haxe PHP runtime its callbacks need under `private/wordpresshx/`. `wphx build` writes an ordinary plugin folder and `dist/<slug>.zip`. A site owner uploads the ZIP through Plugins > Add New Plugin > Upload Plugin, and the server needs no Haxe, Node or build tools.

What is in the Recipe Cards ZIP, as `scripts/examples/test-first-vertical-build.py` lists it by hand:

```text
recipe-cards.php                      the main file with the plugin header
includes/Bootstrap.php, autoload.php  loading
includes/register-adapters.php        add_action and add_filter calls
includes/PrivateBridge.php            the adapters WordPress calls
includes/markup/...                   the server HXX, compiled to PHP classes that load when used
blocks/card/block.json                generated from Card.hx and the block in Site.hx
editor/editor.js                      the editor script of every block, bundled with @wordpress/scripts
editor/editor.asset.php               the official asset file, with the script's handle added
editor/extensions.js, .asset.php      the panel of a recipe's fields
private/wordpresshx/...               your callbacks and the Haxe PHP runtime they need
```

The generated registrations are the ones you would write. From the hand-written expectations in `scripts/scaffold/test-plugin-rest.py`:

```php
\add_action( 'rest_api_init', array( \Typed\Rest\PrivateBridge::class, 'registerRestRoutes' ), 10, 0 );

\register_rest_route( 'typed-rest/v1', '/todos/(?P<id>\\d+)', array(
	'methods'             => \WP_REST_Server::READABLE,
	'callback'            => array( self::class, 'show' ),
	'permission_callback' => array( self::class, 'can_edit_posts' ),
	'args'                => array(
		'id' => array(
			'type'    => 'integer',
			'minimum' => -2147483648,
			'maximum' => 2147483647,
		),
	),
) );
```

Because these are ordinary WordPress calls with named static methods:

- **Other plugins can inspect and unhook them.** `has_filter` finds the callback at its priority and `remove_filter` removes it. `scripts/scaffold/test-plugin-private-wordpress.sh` checks both in WordPress 7.0, and `scripts/scaffold/test-plugin-rest.py` removes the route registration with `remove_action`. This is also why an anonymous function is refused as a hook callback: WordPress removes a callback by its identity.
- **Two WordPressHx plugins can be active together.** Each plugin's PHP is in its own namespace. `scripts/scaffold/test-plugin-markup.py` runs two such plugins side by side.
- **Gutenberg sees a normal block.** The editor test inserts the block from the inserter, publishes, reopens the post and edits the block again, with no editor errors logged ([Recipe Cards README](../examples/first-vertical/README.md#what-is-checked-and-by-which-command), "What is checked", step 7).
- **Removal is normal.** After Deactivate and Delete, the plugin's folder and routes are gone, and so are its settings options: the generated `uninstall.php` deletes exactly the options of its settings, and an option of another plugin with the same prefix stays. The recipes stay too, because they are the site owner's content ([Recipe Cards README](../examples/first-vertical/README.md#what-is-checked-and-by-which-command), "What is checked", step 10). On a multisite network it deletes them on every site (`scripts/lifecycle/test-wordpress.sh`).
- **The build is repeatable.** Two builds of the same project give the same bytes (`scripts/scaffold/test-plugin-rest.py`, `scripts/scaffold/test-plugin-markup.py`).

One precision about "readable". The adapters and the markup classes are compared with PHP that a person reviewed, in the tests named above. The bodies of your callbacks are compiled by Haxe's standard PHP target into `private/wordpresshx/`. That is plain PHP as well, but it is compiler output with Haxe's runtime library, and this page makes no readability claim for it.

"Works with all of WordPress" is the intended architecture, not a current claim. Every check runs in WordPress 7.0; in the current release, 7.2, only Recipe Cards is checked.

## 5. What it costs today

- **Plugin code reads little of WordPress yet.** This is the biggest limit. Hook callbacks, route handlers, settings sanitizers and loaders can read posts and pages (`Posts.list`, `Posts.find`), their stored and rendered content, and the site's name and tagline (`SiteInfo`) through `wordpresshx.api`, whose signatures use only Haxe types ([`packages/cli/README.md`](../packages/cli/README.md#reading-wordpress-from-plugin-code-wordpresshxapi)). They can read and write the plugin's own post types with their post meta and terms, and write WordPress's posts and pages ([writing posts](../packages/cli/README.md#writing-posts-posts)). They cannot read users or other options, write terms, or call any other WordPress function without a Haxe extern that you write. Markup functions cannot call the API; a dynamic block or a settings page intro gets WordPress data only through a loader, ordinary plugin code outside markup that calls the API and hands its typed result to the markup function ([loaders](../packages/cli/README.md#data-from-wordpress-loaders)).
- **A build step.** You edit Haxe and run `wphx build`, or `wphx dev` for a local WordPress 7.0 site that rebuilds on save. The dev loop is tested for scaffolded plugins (`scripts/dev-loop/test-production.sh`), and for Recipe Cards only up to the first ready line (`scripts/examples/test-quick-start.sh`).
- **A supported Node range, three checked versions.** `wphx` supports Node `^22.17.0 || ^24.11.0 || ^26.1.0` with the npm each ships, and CI checks exactly 22.17.0, 24.24.0 and 26.1.0. Another version runs with a warning and no check behind it ([Node and npm versions](../packages/cli/README.md#node-and-npm-versions)).
- **A first run that downloads a lot.** The README quick start builds `wphx` from a clone: from `git clone` to the `wphx dev` ready line it took about 100 s with warm caches and about 2 minutes the first time on a busy 12-core Mac, plus the first download of the WordPress and MariaDB images (about 370 MB compressed). The first run installs 1,506 npm packages (about 560 MB) for the Gutenberg build tooling. CI runs the quick start from a fresh checkout and fails if its commands take more than 300 s (`scripts/examples/test-quick-start.sh`); the measurements are in `wordpresshx-sdk-plan.6.19`.
- **Pre-release.** No package is published; you build `wphx` from a clone. Nothing is released.
- **A narrow capability set.** Hook contracts take `String`, `Int` and `Bool` arguments only: 1,494 WordPress 7.0 core hooks have one (five reviewed by hand; the rest are docblocks narrowed by an override list, about half checked at run time), and other hooks are declared. `GET` routes with `Int` and `String` path parameters, and answers made of records, arrays, `String`, `Int`, `Bool` and enum abstracts. Blocks whose server-rendered attributes are `String`, `Int` and `Bool`, with no stylesheet. Text and checkbox settings. Reading posts, pages and two site options is the only access to WordPress data. Themes are classic themes with seven template slots, and no block themes. The ["Not yet"](what-works.md#not-yet) list is the complete and current one.
- **Markup lives apart.** Server HXX goes in its own package, `<package>.markup`, which reflaxe.php compiles from a small subset of Haxe. Other plugin code cannot call into it: only a registration in `WordPress.plugin` and code inside the package may use it, and anything else is a compile error (`MarkupCrossLane` in `packages/cli/scripts/test-project-api.py`).
- **A new language.** A PHP or TypeScript developer can read the examples on this page without training, but writing Haxe means learning its type system, its tools (Lix, the compiler) and, when something goes wrong in a declaration, a macro's error message instead of a stack trace. `wphx new` sets a project up for the VS Code Haxe extension (hover, completion and diagnostics), but some errors still show only in `wphx dev` ([Editor setup](../packages/cli/README.md#editor-setup)).
- **A smaller community.** Haxe has far fewer users than PHP or TypeScript, so there are fewer answers to search for.

**Is it for me today?**

- Yes, to evaluate: if your plugin's risk is in hooks, REST routes, a settings page or a server-rendered block, and you want to see whether compile-time checks there are worth a build step. The [quick start](../README.md#quick-start) builds and runs Recipe Cards.
- No, to ship: if the plugin must read users, create terms, call other WordPress functions, or go to production this month, write it in PHP.

## 6. Direction

Everything in this section is planned work, not a current capability. The ids are Beads tasks; the parent is `wordpresshx-khj.1`, and the project goal is `wordpresshx-khj`.

**Less to write for the same checks.**

- Settings as a class whose fields are the options, with names, defaults and field types derived (`wordpresshx-khj.1.6`).
- Blocks declared in `WordPress.plugin` beside hooks and routes, more than one per plugin, with a typed render reference (`wordpresshx-khj.1.8`).
- A measured comparison with a hand-written PHP and JavaScript twin, published (`wordpresshx-khj.1.13`).

**More of WordPress.**

- More typed WordPress API bindings after the first one, which reads posts, pages and the site's name and reaches markup through typed loaders (`wordpresshx-khj.1.24`); links and rich HTML in a loader's result, which need run-time checks.
- Object arguments in declared hook contracts.
- Hook contracts for WordPress Core generated from Core's own docblocks, with a reviewed list of corrections (`wordpresshx-khj.1.14`).
- Translatable display text (`wordpresshx-khj.1.9` follow-ups) and versioned upgrade routines for a plugin's stored data.
- Themes and complete sites (`wordpresshx-khj`).

**A WordPress model that is separate from PHP.** Between your declarations and the generated files, the build holds a plan: this plugin has these hooks, routes, options, blocks and capabilities ([ADR-006](adr/006-semantic-plan-and-emitter-contract.md)). The long-term direction is to keep that plan a description of WordPress behavior only, and to keep everything about PHP in the step that writes PHP. Another backend, for example one that writes Rust or Go for a server that implements WordPress's behavior, could then read the same plan.

This is a direction and nothing more. Today the plan's types still import PHP-specific types and carry a PHP namespace; the first step is to remove those (`wordpresshx-khj.1.3`). No other backend exists and none is scheduled. The model would stay WordPress's own model of hooks, routes, options and blocks; it is not a plan for a generic CMS layer.
