# Why WordPressHx

WordPressHx lets you write an ordinary WordPress plugin in one typed language, [Haxe](https://haxe.org), and its inline markup, HXX. The `wphx` command compiles that source into the plain PHP, JavaScript and `block.json` that WordPress and Gutenberg already run. WordPress is not replaced, forked or patched.

This page is for a WordPress developer who has not used Haxe. It shows the mistakes that PHP plus JavaScript lets through, what the same code looks like in Haxe, why Haxe was chosen, and what it costs today.

**How to read the claims.** WordPressHx is pre-release. Every statement about current behavior names the test script that proves it; run the script from the repository root to check it yourself. Planned work says "planned" or "direction" and names its task in the project's Beads tracker (`bd show <id>`). The README lists [what works today](../README.md#what-works-today) and [what does not yet](../README.md#not-yet).

The examples come from [Recipe Cards](../examples/first-vertical/README.md), the one plugin that is checked end to end. `bash scripts/examples/test-first-vertical.sh` builds it, installs its ZIP in a fresh WordPress 7.0 site, and uses every part of it over HTTP and in the block editor.

## 1. What goes wrong in PHP plus JavaScript

WordPress connects a plugin to itself with strings and arrays. That keeps WordPress flexible, and it means WordPress cannot tell a mistake from an intention. Each case below is accepted by PHP and by WordPress without an error.

### Hooks are named by strings

```php
add_filter( 'the_tilte', 'recipe_cards_label' );            // misspelt hook: never runs, no error

add_filter( 'the_title', 'recipe_cards_badge' );            // accepted_args defaults to 1
function recipe_cards_badge( $title, $post_id ) { /* ... */ }  // PHP throws "Too few arguments" when a title is shown
```

The hook name, the number of arguments and their types are a convention between your code and WordPress Core. Nothing checks it until the hook fires.

### Errors show at run time, or never

```php
function recipe_cards_convert( WP_REST_Request $request ) {
	$grams = (int) $request['gram'];   // the route captures "grams": this is always 0
	return array( 'grams' => $grams, 'ounces' => (int) round( $grams / 28.349523125 ) );
}
```

The route answers 200 with a wrong number. Many WordPress mistakes report themselves through `_doing_it_wrong()` or a PHP warning, and a site shows those only when `WP_DEBUG` is on.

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

A settings page needs `add_options_page`, `register_setting`, a section, `add_settings_field`, a field callback that prints the input, and a form with `settings_fields` and `submit_button`. The option name is written in the registration, in the field, in the input's `name` and in each `get_option`. The settings group is written in `register_setting` and in `settings_fields`. If two of those differ, the page still loads, and the field does not save.

### Two languages share no types

PHP builds a REST answer as an array. The JavaScript that reads it has its own idea of the fields. The same is true of block attributes. Each side can be correct on its own while the two disagree.

### PHPStan and TypeScript each cover half

PHPStan or Psalm check the PHP. TypeScript checks the browser code. Each stops at its own language, and neither reads `block.json`, so no tool checks the places where the three meet. Those places are where the mistakes above live.

## 2. What the same code looks like in WordPressHx

Recipe Cards declares its hooks, routes and settings page in one call, in [`Site.hx`](../examples/first-vertical/src/recipe/cards/Site.hx):

```haxe
WordPress.plugin({
	hooks: [
		Hook.action(Hooks.init, Kitchen.open),
		Hook.filter(Hooks.theTitle, Kitchen.labelRecipe)
	],
	routes: [
		Rest.get({
			namespace: "recipe-cards/v1",
			path: "/convert/(?P<grams>\\d+)",
			permission: Permission.Public,
			handler: Kitchen.convert
		}),
		Rest.get({
			namespace: "recipe-cards/v1",
			path: "/kitchen",
			permission: Permission.Capability("edit_posts"),
			handler: Kitchen.status
		})
	],
	settingsPages: [/* shown below */]
});
```

`WordPress.plugin` runs while the compiler runs. It reads this declaration and the methods it names, reports mistakes at the line that causes them, and hands `wphx build` what it needs to write the plugin's PHP.

The compile errors quoted below are the exact text the tests expect. `packages/cli/scripts/test-project-api.py` compiles one small wrong program for each and checks the message, the file, the line and the marked source text. CI runs it through `scripts/scaffold/test-production.sh`.

### Hooks are typed references

`Hooks.theTitle` is a value whose type says what WordPress passes: `(title:String, postId:Int) -> String`. There is no hook name to misspell, and a string is refused:

```text
Hook.filter requires a reviewed hook reference from wordpresshx.WordPress.Hooks, such as Hooks.theTitle
```

A callback whose second parameter is a `String`:

```text
Hook.filter callback negative.WrongArgumentType.decorate parameter postId has type String, but `the_title` passes postId:Int at position 2
```

A filter that returns the wrong type, an action that returns a value, a callback with too many parameters and a duplicate registration are compile errors in the same way.

WordPress Core is checked at compile time, but other plugins and themes are not, so the generated callback also checks at run time. If another plugin calls `apply_filters( 'the_title', null )`, the generated adapter returns the value unchanged and reports through `_doing_it_wrong()`; your Haxe method never sees a value of the wrong type. `packages/cli/scripts/test-project-api.py` compares that adapter with PHP reviewed by hand, and `scripts/scaffold/test-plugin-private-wordpress.sh` checks in WordPress 7.0 that a caller that passes null or too few arguments gets its value back and causes no fatal error.

Limit today: `Hooks` holds five reviewed hooks (`init`, `the_title`, `rest_api_init`, `admin_menu`, `admin_init`), and a plugin cannot declare more. See [Direction](#6-direction).

### A route handler takes typed parameters

```haxe
public static function convert(grams:Int):Conversion {
	return {grams: grams, ounces: Math.round(grams / GRAMS_PER_OUNCE)};
}
```

The handler does not read a request array. Its parameter `grams` must match a named group of the path, so the `gram` mistake from section 1 does not compile:

```text
Rest.get handler negative.RouteGroupMismatch.show parameter todoId has no named group (?P<todoId>...) in the route path /todos/(?P<id>\d+)
```

The return type `Conversion` is a record of typed fields, and the build refuses a field type it cannot encode as JSON.

The generated PHP declares `grams` to WordPress as an integer argument and checks it again before it calls `convert`. In WordPress 7.0, `convert/250` answers `{"grams":250,"ounces":9}`, `convert/flour` is a 404, and a number above Haxe's 32-bit `Int` range is a 400 (`scripts/examples/test-first-vertical.sh`, step 3).

### A route without a permission does not compile

```text
Rest.get route GET todo/v1/todos/(?P<id>\d+) must declare `permission`: WordPress requires a permission_callback for every route. Use Permission.Public for a route anyone may call, or Permission.Capability("edit_posts") for users with that capability
```

A public route is still possible. You have to write `Permission.Public`, so it is a decision that a reviewer can see. The build then writes the `permission_callback` itself: `__return_true` for `Permission.Public`, and a `current_user_can` check for `Permission.Capability`. The expected PHP lines are written by hand in `scripts/scaffold/test-plugin-rest.py`, which also calls the routes over HTTP. For Recipe Cards, `/kitchen` answers 401 to a visitor, 403 to a subscriber and `{"open":true}` to an administrator (`scripts/examples/test-first-vertical.sh`, step 3).

### Markup is escaped by where a value appears

The front end of the Recipe Cards block, from [`RecipeCard.hx`](../examples/first-vertical/src/recipe/cards/markup/RecipeCard.hx):

```haxe
public static function render(dish:String, minutes:Int, vegetarian:Bool):ServerMarkup {
	return <article class="recipe-card" data-dish={dish}>
		<h3 class="recipe-card__dish">{dish}</h3>
		<p class="recipe-card__time">Ready in {minutes} minutes</p>
		<if {vegetarian}><p class="recipe-card__tag">Vegetarian</p></if>
	</article>;
}
```

This is server HXX. It compiles to one PHP string expression in which each value goes through the WordPress escaper for its position. The test fixture's block, which has the same shape, compiles to this PHP, and `scripts/scaffold/test-plugin-dynamic-block.py` compares it with a copy reviewed by hand:

```php
public static function render(string $title, int $count, bool $highlighted): string {
	return '<section class="typed-card" data-title="' . \esc_attr( $title ) . '"><h2>' . \esc_html( $title ) . '</h2><p>' . \esc_html( (string) $count ) . ' items</p>' . ( $highlighted ? '<strong>Featured</strong>' : '' ) . '</section>';
}
```

You do not choose the escaper, and there is no way to leave it out:

- text goes through `esc_html`, an attribute through `esc_attr`, a URL attribute through `esc_url`;
- a plain `String` in `href` does not compile: "WPXHXX2020 href on <a> is a URL position and accepts ValidatedUrl, found String";
- `<script>`, `onclick`, inline `style` and raw HTML attributes are compile errors;
- a function that hands markup to WordPress must return `ServerMarkup`, and a `String` cannot be turned into one.

`packages/hxx/scripts/test-server.sh` checks the compile errors and the generated PHP. `packages/hxx/scripts/test-server-wordpress.sh` renders hostile input in every position in WordPress 7.0. For Recipe Cards, the editor test types a dish name with `&` and finds it escaped on the public page (`scripts/examples/test-first-vertical.sh`, step 6).

The guarantee has a stated boundary: it holds for code the WordPressHx compiler compiles. A project's own compiler macros, or a library that replaces SDK modules, are outside it ([ADR-012](adr/012-output-context-safety.md)). Server HXX is also still small: text, numbers, attributes, URLs, `<if>` and `<for>` over a list of strings.

### A block's attributes are declared once

[`RecipeAttributes.hx`](../examples/first-vertical/src/recipe/cards/editor/RecipeAttributes.hx) is the only place that lists the attributes:

```haxe
final class RecipeAttributes {
	@:wpDefault("Untitled dish")
	public final dish:String;

	@:wpDefault(30)
	public final minutes:Int;

	@:wpDefault(false)
	public final vegetarian:Bool;
	// plus a private constructor today
}
```

Three things use it:

- **`block.json`** is generated from it. The Recipe Cards build test compares the generated file with a hand-written copy (`scripts/examples/test-first-vertical-build.py`).
- **The editor view** receives `EditProps<RecipeAttributes>`, so `attributes.minutes` is an `Int`, and `EditAttributes.set(props, selected -> selected.minutes, attributes.minutes + 5)` is checked against the field's type. A value of the wrong type is compile error `WPX6103`, "attribute ... expects ..., found ..." (`packages/gutenberg/scripts/test-static-block.sh`).
- **The server render function** must take exactly these attributes, with these names and types, in this order. In the test fixture, whose block has a `count:Int` attribute, changing the render parameter to `count:String` stops the build with an error that starts "The dynamic block typed-cards/card renders with typed.cards.markup.CardView.render(title:String, count:Int, highlighted:Bool):ServerMarkup, but reflaxe.php compiles typed.cards.markup.CardView.render as" (`scripts/scaffold/test-plugin-dynamic-block.py`).

Posts are not checked at compile time, so the generated `render_callback` checks each stored attribute's type. For a value of another type it renders nothing and calls `_doing_it_wrong()`. `scripts/scaffold/test-plugin-blocks.py` checks in WordPress 7.0 that hostile attributes render escaped and mistyped ones render nothing.

The attribute class is wordier than it should be. A shorter form is planned (`wordpresshx-khj.1.5`).

### A settings page is one declaration

```haxe
SettingsPage.options({
	slug: "recipe-cards",
	title: "Recipe cards",
	menuTitle: "Recipe cards",
	capability: SettingsCapability.ManageOptions,
	settings: [
		Setting.field("recipe_cards_footer", "Card footer", Kitchen.cleanFooter),
		Setting.field("recipe_cards_show_time", "Show cooking time", Kitchen.keepShowTime)
	],
	intro: SettingsIntro.render
})
```

Each option name is written once here. A setting's type comes from its sanitize method: `Kitchen.cleanFooter` is `(String) -> String`, so the field is a text input; `Kitchen.keepShowTime` is `(Bool) -> Bool`, so it is a checkbox.

The build writes the WordPress Settings API calls: `add_options_page`, `register_setting` with the sanitize callback, `add_settings_field`, the form with `settings_fields` and `submit_button`, and inputs whose value goes through `esc_attr`. WordPress itself then enforces the capability and the nonce.

A page without a capability, an option name without the plugin's prefix, a duplicate option, and a sanitize method that takes one type and returns another are compile errors (`packages/cli/scripts/test-project-api.py`). For example:

```text
Setting.field name `blogname` must start with `hook_tracer_` (the plugin slug), use lowercase letters, digits, and underscores, and have at most 191 characters: WordPress asks plugins to prefix the options they own
```

`scripts/scaffold/test-plugin-settings.py` checks the page over HTTP as an administrator and as a subscriber, with a valid and a forged nonce, and with a hostile stored value. `scripts/examples/test-first-vertical.sh` (step 5) does the same for Recipe Cards.

Limits today: text fields and checkboxes only, on a page under the Settings menu. The README's ["Not yet"](../README.md#not-yet) list says whether the rest of the plugin can read the saved values; that work is task `wordpresshx-sdk-plan.5.17`.

### Types cross the PHP and JavaScript line

Today this is true for block attributes: one Haxe class types the editor script, which runs in the browser, and the render function, which runs in PHP, and it produces `block.json` between them.

It is not yet true for REST. A route's response record is typed on the server, but WordPressHx does not generate a typed browser client for it. That is planned (`wordpresshx-sdk-054`).

### What about the size of the code?

This page makes no claim that a WordPressHx plugin is shorter than its PHP and JavaScript equivalent. A benchmark is under way (`wordpresshx-khj.1.13`): a separate author writes Recipe Cards in idiomatic PHP and JavaScript from its behavior description, that version must pass the same WordPress checks, and a script counts both. The project will publish the measured ratio, whichever way it falls.

## 3. Why Haxe

Haxe is a statically typed, open-source language with a syntax close to TypeScript or ActionScript. It was chosen for five properties that this work needs together.

**It compiles to both PHP and JavaScript.** Haxe has had a PHP target and a JavaScript target for many years. One language can therefore describe a value on both sides of WordPress. In a WordPressHx plugin, your callbacks compile to PHP with Haxe's own PHP target, server HXX compiles to PHP with this project's compiler (reflaxe.php), and the editor code compiles to JavaScript with [Genes](https://github.com/fullofcaffeine/genes-ts). `wphx build` runs all three.

**Macros run your declarations at compile time.** A Haxe macro is ordinary Haxe code that the compiler runs on the typed program. `WordPress.plugin`, `Rest.get` and `DynamicBlock.register` are macros. That is how a route can be compared with its handler's parameters, how an error can carry a WordPress-specific explanation at the right line, and how `block.json` and the PHP registration come from the same declaration without a separate code generator or a configuration file. Every compile error quoted on this page comes from project code of this kind, running inside the Haxe compiler.

**Abstracts, enums and pattern matching make wrong values hard to build.** `ServerMarkup` is an abstract type over a string with no constructor and no conversion from `String`, so only the HXX compiler can make one. `ValidatedUrl` works the same way for URL attributes. `Permission` is an enum with two cases, `Public` and `Capability(name)`, so "no decision" is not a value. `Hooks.theTitle` carries its callback signature as a type parameter. At run time these cost nothing: an abstract compiles to the plain string or integer underneath.

**Types are inferred.** `final attributes = props.attributes;` needs no annotation, and neither does the `next` in `onChange={next -> ...}`. Typed code does not have to be annotated code.

**HXX is typed markup on both sides.** On the server, HXX compiles to escaped PHP strings as shown above. In the editor, the same syntax compiles to React elements for Gutenberg, with component props checked: [`RecipeEditor.hx`](../examples/first-vertical/src/recipe/cards/editor/RecipeEditor.hx) uses `<PlainText>` and `<Button>` from WordPress's own packages. A function's return type, `ServerMarkup` or `BrowserNode`, says which side it is for.

### Compared with the alternatives

| | Hook name and callback shape | Route parameters and permission | Escaping | Block attributes across `block.json`, editor and PHP |
| --- | --- | --- | --- | --- |
| **"Just be careful"** | review and run-time testing | review; a `WP_DEBUG` notice for a missing permission | review | review |
| **PHP with PHPStan or Psalm** | PHP types are checked; with WordPress stubs and extensions, some callback shapes too. A misspelt hook name is still a valid string | handler body is checked; the link between the path's groups and what the handler reads is not | not checked by the type system; coding-standard sniffs flag unescaped `echo` | PHP side only |
| **TypeScript plus PHP** | browser side only | browser side only | JSX escapes text in the editor; PHP output is unchanged | editor side can be typed, sometimes from `block.json`; the PHP render is separate |
| **WordPressHx today** | compile error, for the five reviewed hooks | compile error | chosen by the compiler from the value's position | one declaration; mismatch is a compile error |

This comparison is about what each approach can check, and it is honest in the other direction too. PHPStan, Psalm, PHPCS and TypeScript are mature, cover all of WordPress, need no new language and work on the plugin you already have. WordPressHx covers a narrow set of capabilities today. If your pain is general PHP type errors, PHPStan solves that now. WordPressHx is aimed at the mistakes between PHP, JavaScript, `block.json` and WordPress's string conventions, which those tools do not see.

## 4. Native output, not a new platform

WordPressHx has no runtime of its own inside WordPress. `wphx build` writes an ordinary plugin folder and `dist/<slug>.zip`. A site owner uploads the ZIP through Plugins > Add New Plugin > Upload Plugin, and the server needs no Haxe, Node or build tools.

What is in the Recipe Cards ZIP, as `scripts/examples/test-first-vertical-build.py` lists it by hand:

```text
recipe-cards.php                      the main file with the plugin header
includes/Bootstrap.php, autoload.php  loading
includes/register-adapters.php        add_action and add_filter calls
includes/PrivateBridge.php            the adapters WordPress calls
includes/markup/...                   the server HXX, compiled to PHP classes
blocks/recipe/block.json              generated from RecipeAttributes and Editor.hx
blocks/recipe/editor.js               bundled with @wordpress/scripts
blocks/recipe/editor.asset.php        the official asset file, unchanged
private/wordpresshx/...               your callbacks, compiled by Haxe's PHP target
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
- **Gutenberg sees a normal block.** The editor test inserts the block from the inserter, publishes, reopens the post and edits the block again, with no editor errors logged (`scripts/examples/test-first-vertical.sh`, step 6).
- **Removal is normal.** After Deactivate and Delete, the plugin's folder and routes are gone (`scripts/examples/test-first-vertical.sh`, step 7).
- **The build is repeatable.** Two builds of the same project give the same bytes (`scripts/scaffold/test-plugin-rest.py`, `scripts/scaffold/test-plugin-markup.py`).

One precision about "readable". The adapters and the markup classes are compared with PHP that a person reviewed, in the tests named above. The bodies of your callbacks are compiled by Haxe's standard PHP target into `private/wordpresshx/`. That is plain PHP as well, but it is compiler output with Haxe's small runtime library, and this page makes no readability claim for it.

"Works with all of WordPress" is the intended architecture, not a current claim. WordPress 7.0 is the only version tested.

## 5. What it costs today

- **A build step.** You edit Haxe and run `wphx build`, or `wphx dev` for a local WordPress 7.0 site that rebuilds on save. The dev loop is tested for scaffolded plugins (`scripts/dev-loop/test-production.sh`), and for Recipe Cards only up to the first ready line (`scripts/examples/test-quick-start.sh`).
- **An exact Node version.** `wphx` accepts only Node 22.17.0 for now. A tested range is planned (`wordpresshx-sdk-plan.6.2`).
- **A slow first run.** The README quick start, from a fresh clone on a loaded macOS machine, took 706 seconds in one recorded measurement: 364 s to build `wphx` and install its pinned tools, 133 s for `wphx build`, and 176 s for `wphx dev` to start WordPress. CI's quick-start step, which runs after the tools are installed, takes 73 seconds. Both numbers, and the plan to get a fresh clone under five minutes, are in `wordpresshx-sdk-plan.6.19`; they are recorded measurements, not a tested limit.
- **Pre-release.** No package is published; you build `wphx` from a clone. Nothing is released, and the repository has no license grant yet.
- **A narrow capability set.** Five hooks. `GET` routes with `Int` and `String` path parameters and flat record answers. One block per plugin with `String`, `Int` and `Bool` attributes and no stylesheet. Text and checkbox settings. No typed access to posts, users or options from plugin code. No themes. The README's ["Not yet"](../README.md#not-yet) list is the complete and current one.
- **A new language.** A PHP or TypeScript developer can read the examples on this page without training, but writing Haxe means learning its type system, its tools (Lix, the compiler) and, when something goes wrong in a declaration, a macro's error message instead of a stack trace. Editor support for a `wphx` project is not set up by the tool yet (`wordpresshx-khj.1.12`).
- **A smaller community.** Haxe has far fewer users than PHP or TypeScript, so there are fewer answers to search for.

If you need a plugin in production this month, write it in PHP. If you want to see whether compile-time checks at these seams are worth a build step, the [quick start](../README.md#quick-start) builds and runs Recipe Cards.

## 6. Direction

Everything in this section is planned work, not a current capability. The ids are Beads tasks; the parent is `wordpresshx-khj.1`, and the project goal is `wordpresshx-khj`.

**Less to write for the same checks.**

- Settings as a class whose fields are the options, with names, defaults and field types derived (`wordpresshx-khj.1.6`).
- REST paths as templates such as `/convert/{grams}`, with the pattern taken from the parameter's type, and one namespace per plugin (`wordpresshx-khj.1.7`).
- Block attributes from field initializers, without the constructor (`wordpresshx-khj.1.5`).
- Blocks declared in `WordPress.plugin` beside hooks and routes, more than one per plugin, with a typed render reference (`wordpresshx-khj.1.8`).
- A measured comparison with a hand-written PHP and JavaScript twin, published (`wordpresshx-khj.1.13`).

**More of WordPress.**

- Typed bindings to WordPress functions, starting with reading posts and options (`wordpresshx-khj.1.1`).
- Hook contracts that a plugin author declares, for custom and third-party hooks such as WooCommerce's (`wordpresshx-khj.1.2`).
- Hook contracts for WordPress Core generated from Core's own docblocks, with a reviewed list of corrections (`wordpresshx-khj.1.14`).
- Activation, deactivation, uninstall and translations (`wordpresshx-khj.1.9`).
- A typed browser client for a plugin's REST routes (`wordpresshx-sdk-054`).
- Themes and complete sites (`wordpresshx-khj`).

**A WordPress model that is separate from PHP.** Between your declarations and the generated files, the build holds a plan: this plugin has these hooks, routes, options, blocks and capabilities ([ADR-006](adr/006-semantic-plan-and-emitter-contract.md)). The long-term direction is to keep that plan a description of WordPress behavior only, and to keep everything about PHP in the step that writes PHP. Another backend, for example one that writes Rust or Go for a server that implements WordPress's behavior, could then read the same plan.

This is a direction and nothing more. Today the plan's types still import PHP-specific types and carry a PHP namespace; the first step is to remove those (`wordpresshx-khj.1.3`). No other backend exists and none is scheduled. The model would stay WordPress's own model of hooks, routes, options and blocks; it is not a plan for a generic CMS layer.
