# Density benchmark: Recipe Cards in Haxe and in PHP+JS

WordPressHx says that Haxe is a better way to write WordPress plugins than
hand-written PHP and JavaScript. One part of "better" is less code to write and
read. This benchmark measures that part: it compares the Haxe source of the
example plugin [Recipe Cards](../examples/first-vertical/README.md) with a
twin of the same plugin, written by hand in PHP and JavaScript.

We measure before we claim. NextJsHx, a sibling project, did the same against
a TypeScript twin of its app and found that its Haxe needed 1.72 times the
twin's code tokens.

**Result:** Recipe Cards' Haxe code needs **0.90 times** the twin's code
tokens, and **1.00 times** when the project configuration files are counted
too. Haxe needs less for the REST routes (0.72) and the settings page (0.54),
and more for the block (1.31) and the action and filter (1.12). So WordPressHx
is not clearly denser than PHP+JS today. The epic `wordpresshx-khj.1` tracks
the work to make it so.

## The twin

[`recipe-cards-php/`](recipe-cards-php) is an ordinary WordPress plugin with
the slug `recipe-cards`. It is written the way an experienced WordPress
developer would write it today:

| File | What it does |
| --- | --- |
| `recipe-cards.php` | The plugin header, and `require_once` of the four files below. |
| `includes/hooks.php` | The `init` action, which marks the kitchen open for the request, and the `the_title` filter. |
| `includes/rest-api.php` | `register_rest_route` for the public `convert/<grams>` route (a JSON-schema `integer` argument, so WordPress validates and casts it) and the `kitchen` route (a `permission_callback` that checks `edit_posts`). |
| `includes/block.php` | `register_block_type` from the built `block.json`. |
| `src/recipe/block.json` | The block metadata, with `"render": "file:./render.php"`. |
| `src/recipe/index.js` | The edit view in JSX, built with `@wordpress/scripts` 31.5.0 from the committed `package-lock.json`. |
| `src/recipe/render.php` | The front end, with `get_block_wrapper_attributes` and `esc_html`. |
| `includes/settings.php` | Settings > Recipe cards with the Settings API: `register_setting` with sanitize callbacks, `add_settings_field` for the text field and the checkbox, and the intro with the saved values escaped. `options.php` checks the nonce and the capability. |

The twin has no translations, because the Haxe side cannot have them yet.
Adding them would make the twin larger.

### How the twin was kept independent

The twin is only a fair comparison if it was not shaped by the Haxe design. So
the agent that wrote it worked only from a description of the behavior:

- [`examples/first-vertical/README.md`](../examples/first-vertical/README.md);
- the assertions in
  [`scripts/examples/test-first-vertical.py`](../scripts/examples/test-first-vertical.py)
  and
  [`scripts/examples/first-vertical-playwright.mjs`](../scripts/examples/first-vertical-playwright.mjs),
  and the test helpers that they run in WordPress;
- WordPress's own documentation and conventions.

The agent did not open `examples/first-vertical/src/`, the example's
configuration files, or any build output until the twin was committed. The
counting script was written after that, in a later commit. The order is in
the Git history of this directory.

### Where the twin copies the Haxe build's output

The checks compare exact markup and messages. In these places the twin had to
produce what the Haxe build produces, where a PHP developer might have written
something a little different:

- **Markup without whitespace between tags.** The checks look for the card,
  the settings intro and the field rows as single strings. A PHP template with
  one tag per line would add newlines, so the twin writes this markup with
  `printf`.
- **`checked` and `>`.** The checkbox must end in ` checked>`. WordPress's
  `checked()` helper writes ` checked='checked'`, so the twin writes the
  attribute itself. The inputs end in `>`, not ` />`.
- **The card's class.** The card must be `<article class="recipe-card" ...>`.
  The twin keeps `get_block_wrapper_attributes` and turns off the generated
  `wp-block-recipe-cards-recipe` class with `"className": false` in
  `block.json` (4 tokens).
- **32-bit bounds on `grams`.** A value above 2147483647 must get WordPress's
  "grams must be between -2147483648 (inclusive) and 2147483647 (inclusive)".
  That is the range of a Haxe `Int`. The twin sets the same `minimum` and
  `maximum` (9 tokens).

The check expects one difference: a wphx build has a generated `Bootstrap`
class that activation boots, and the twin has none.

### Scope differences found after reading the Haxe source

Both sides pass the same checks, but each side has some code that the other
does not have:

| Only in the twin | Tokens |
| --- | --- |
| `defined( 'ABSPATH' ) \|\| exit;` in each of the five PHP files that are not templates | 35 |
| A `current_user_can` check at the top of the settings page callback (WordPress already checks the menu capability) | 12 |
| `sanitize_text_field` in the footer sanitizer, which also removes tags and line breaks | 6 |
| `'required' => true` on `grams`, and `$schema` in `block.json` | 8 |

| Only in the Haxe source | Tokens |
| --- | --- |
| The constructor in `RecipeAttributes.hx`, which the attribute class needs | 36 |
| The typed route answers `Conversion` and `KitchenStatus` | 25 |
| CSS class names on the edit view's elements, and a placeholder | 18 |

Import lines are in both totals: 120 tokens on 12 lines in Haxe, 57 tokens on
11 lines in the twin. Haxe imports name full package paths, for example
`import wordpress.hx.gutenberg.block.BlockProps;` (11 tokens).

## Run it

The twin's WordPress check needs Docker with Compose v2, Node 22.17.0 with
npm 10.9.2, Python 3 and Git:

```sh
bash benchmarks/test-recipe-cards-php.sh
```

It copies the twin to a temporary directory, runs `npm ci`, `wp-scripts build`
and `wp-scripts plugin-zip`, and then runs
`scripts/examples/test-first-vertical.py --twin` on the ZIP. These are the
same assertions that `scripts/examples/test-first-vertical.sh` runs on the
wphx build:

- install through `Plugin_Upgrader`, and activation without output;
- the routes for a visitor, a subscriber and an administrator;
- the title filter in REST and on the public page;
- the settings page: defaults, a valid save, a forged nonce and a subscriber;
- the block in the editor with Playwright;
- removal.

Expect the last line `Recipe Cards twin WordPress check passed`. It took
about 5 minutes locally, of which `npm ci` took about 3. CI does not run it
(see [Not covered](#not-covered)).

The count needs only Python 3 and Git:

```sh
python3 benchmarks/count-density.py           # the table below
python3 benchmarks/count-density.py --files   # also each file, part and exclusion
python3 benchmarks/count-density.py --json
python3 benchmarks/count-density.py --self-test
```

`scripts/check-repository.sh` runs the self-test and the count. So CI fails
if a file of either side is added or removed without a place in the script's
file table, or if a declaration that the table names in `Site.hx` or
`Kitchen.hx` is renamed. It does not check the numbers in this page.

## How it counts

[`count-density.py`](count-density.py) describes its rules in its docstring.
In short:

- One lexical tokenizer counts Haxe, PHP, JavaScript with JSX and JSON. A
  token is a name, a number, a string, an operator or a punctuation mark.
  Comments and whitespace are not tokens.
- Markup counts the same in HXX, in JSX and in HTML inside a PHP string:
  `<`, the tag name, each attribute name, `=`, each value, braces, `/`, `>` and
  each word of text. So neither side gets markup for one token.
- The plugin header of `recipe-cards.php` is a PHP comment, but WordPress reads
  it as configuration. Each header line counts 3 tokens, the same as a JSON
  member.
- A line counts when a token is on it.
- Each file belongs to one capability. `Site.hx` and `Kitchen.hx` declare
  several capabilities, so the script splits them by named declaration (for
  example `hooks: [...]` or `function convert`).
- Not counted: lock files, `.wphx/` (wphx writes it), the example's unit test
  (the twin has none), documentation, ignore files and build output. The
  script lists each exclusion with its reason.

## Measured numbers

Measured on 2026-12-03 with the sources as they are in this directory and in
`examples/first-vertical`. "Ratio" is Haxe divided by twin: below 1.00 means
Haxe needs less.

| Capability | Haxe tokens | Twin tokens | Ratio | Haxe lines | Twin lines | Ratio |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Action and filter | 93 | 83 | 1.12 | 12 | 15 | 0.80 |
| REST routes | 154 | 215 | 0.72 | 28 | 50 | 0.56 |
| Dynamic block | 553 | 422 | 1.31 | 68 | 83 | 0.82 |
| Settings page | 227 | 420 | 0.54 | 31 | 77 | 0.40 |
| Plugin declaration | 42 | 46 | 0.91 | 10 | 12 | 0.83 |
| Project config | 165 | 53 | 3.11 | 61 | 18 | 3.39 |
| **Code (all but config)** | **1069** | **1186** | **0.90** | 149 | 237 | 0.63 |
| **Total** | **1234** | **1239** | **1.00** | 210 | 255 | 0.82 |

"Project config" is `wordpress-hx.json`, `package.json` and `.haxerc` on the
Haxe side, and `package.json` in the twin. `wphx new` wrote the Haxe files and
nobody edited them, but they are committed and the build reads them.

## What the numbers mean

- **Haxe saves the most where WordPress needs registration code.** The
  settings page needs about half the tokens (0.54): one `SettingsPage.options`
  declaration replaces `register_setting`, `add_settings_section`,
  `add_settings_field`, the field callbacks and the page callback. The routes
  need 0.72: the handler's typed parameter replaces the argument schema.
- **The block costs more in Haxe (1.31).** The attribute class with its
  constructor (81 tokens) is longer than the same attributes in `block.json`,
  `EditAttributes.set(props, selected -> selected.dish, next)` (14 tokens) is
  longer than `setAttributes( { dish: value } )` (8 tokens), and the editor
  file has six imports with full package paths.
- **Fewer lines is not less code.** Haxe has 0.63 times the twin's code lines
  but 0.90 times its tokens, because the WordPress PHP style puts each array
  member and argument on its own line.
- **The result is sensitive to small choices.** If the twin dropped the code
  that only it has (61 tokens, above), the code ratio would be 0.95. If the
  Haxe edit view dropped its class names and placeholder (18 tokens), it would
  be 0.89. A difference of 10% is within what style alone can change.
- **Tokens do not measure safety.** The same Haxe code also gets compile-time
  checks that the twin does not have: misspelt hooks, missing permissions,
  route parameters that do not match the path, and render functions that do
  not match the block's attributes are compile errors (see the
  [root README](../README.md#why-write-a-plugin-in-haxe)). The twin finds the
  same mistakes only at run time, or never. That is a real advantage, but it
  is not "less code".

## Not covered

- **One small plugin.** Recipe Cards uses each capability once. A plugin with
  many routes, settings or blocks could change the ratios in either direction.
- **One twin, by one agent.** Another experienced developer could write a
  shorter or longer twin. The twin was written to the WordPress coding
  standards by habit, but no linter (PHPCS with WPCS, ESLint) was run on it.
- **CI does not run the twin's WordPress check.** The `haxe (compiler)` lane
  already took 679 s of its 900 s budget on the latest `main` run. The other
  lanes take 265 to 420 s, and this check adds an `npm ci` of about 1,500
  packages, a WordPress site and a Playwright run. The check was run locally
  and passed (exit code 0). CI runs only the count.
- **Only authored code is counted**, not reading time, compile time, how
  often a change breaks something, or the size of the generated plugin.
- **Translations** are on neither side.
