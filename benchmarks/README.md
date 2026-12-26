# Density benchmark: Recipe Cards in Haxe and in PHP+JS

WordPressHx says that Haxe is a better way to write WordPress plugins than
hand-written PHP and JavaScript. One part of "better" would be less code to
write and read. This benchmark measures that part. It compares the Haxe source
of a small plugin, Recipe Cards, with a twin of the same plugin, written by
hand in PHP and JavaScript.

**The plugin that is measured stays as it is.**
[`recipe-cards-haxe/`](recipe-cards-haxe) is the source of the example plugin
[Recipe Cards](../examples/first-vertical/README.md) as it was on 2026-12-25.
The example may grow; this copy and its twin do not grow with it, so the
numbers here and in [costs.md](costs.md) always compare the same behavior.
"Recipe Cards" on this page means this copy. Its project files
(`wordpress-hx.json`, `package.json` and the locks) are the example's own:
[`copy-haxe-project.sh`](copy-haxe-project.sh) puts the two together.

We measure before we claim. NextJsHx, a sibling project, did the same against
a TypeScript twin of its app and found that its Haxe needed 1.72 times the
twin's code tokens.

**Result: in this example Haxe needs less code, but not for every part.**
Recipe Cards' Haxe code needs **0.69 to 0.74 times** the twin's code tokens.
The range comes from how the twin's PHP is laid out: 0.69 against the twin
as written, in seven PHP files, and 0.74 against the same PHP in one file
(with `uninstall.php` beside it, which WordPress requires as its own file).
With the project configuration files counted, it is 0.74 to 0.79. Haxe needs
less for the settings page and its cleanup (0.39 to 0.40), the REST routes
(0.63 to 0.70), the
three routes that read posts through the typed WordPress API (0.40 to 0.44)
and the recipe card block (0.83 to 0.86), about the same for the block with
loaded data (1.02, or 1.13 with its share of the shared imports; see below),
and more for the action and filter. Other reasonable
counting rules give Haxe 0.55 to 0.72 (see
[How much the counting rule matters](#how-much-the-counting-rule-matters)).
One small plugin and one twin are not a general result.

The latest recipes block (`wordpresshx-khj.1.24`), which lists posts that a
loader read from WordPress, cost Haxe 1.36 times the twin's tokens (439
against 322) when it came, and took the code ratio from 0.71 to 0.77 to 0.80
to 0.86. Most of the difference was package and import lines: 129 of its
tokens against 26 in the twin. Since each lane has one `import.hx` (`wordpresshx-khj.1.72`,
see [How it counts](#how-it-counts)), it costs **1.02 times** the twin's
tokens (331 against 322). That figure counts the two `import.hx` files and
`Site.hx`'s wildcard imports in "Plugin declaration", as code that several
capabilities share, and the headline ratios above use that count. Split
evenly instead, each `import.hx` over the modules of its package and each
wildcard line over the blocks and pages it serves, the block's share is 35
tokens, and it costs **1.13 times** the twin's (374 against 332). Without
import lines on either side it is 1.11. The Haxe side still declares more
pieces: an attributes class, a loader function in `Kitchen.hx`, a block entry
in `Site.hx` and a markup function that must take the attributes record even
though it does not read it.
The twin writes the same block as `block.json`, a JSX edit view and a
`render.php` whose `get_posts` call and loop are short. What the Haxe side
gets for those tokens is not in the count: the loader's result is typed and
checked before markup gets it, the post title can only reach markup as
escaped text, and a render function that does not match the loader is a
compile error. Making the common case denser, for example a render function
that may leave out an attributes record it does not read, is tracked as API
work under the epic `wordpresshx-khj.1`.

The ratio moved with the API. Deleting a plugin's settings options on
uninstall (`wordpresshx-khj.1.9`) took the code ratio from 0.74 to 0.81 to
0.70 to 0.77: the twin needs an `uninstall.php` of 84 tokens for the same
behavior, and Recipe Cards declares nothing, because a plugin with settings
deletes them by default. Before that, before REST answers could be lists, nested
records and `Post` itself (`wordpresshx-khj.1.23`), the code ratio was 0.84
to 0.91 (0.91 to 0.98 with configuration); before routes became one line
each, with a path template and the plugin's REST namespace
(`wordpresshx-khj.1.7`), 0.89 to 0.97 (0.95 to 1.04); and before block
attributes came from field initializers (`wordpresshx-khj.1.5`), 0.92 to 1.01
(1.00 to 1.09). Settings as a class whose fields are the options
(`wordpresshx-khj.1.6`) took the settings page from 0.54 to 0.57 to 0.51 to
0.54. The code ratio stayed where it was, because the `card` route and the
render function's settings reads came with that change, on both sides.
Declaring the block in `WordPress.plugin`, with its render function taking
the attributes as one record (`wordpresshx-khj.1.8`), took the block from
1.14 to 1.18 to 1.10 to 1.14 and the code ratio from 0.70 to 0.77 to 0.69 to
0.76: the 101-token editor entry `Editor.hx` became a 48-token entry in
`Site.hx`, and the imports and `recipe.` reads it needs. The twin did not
change: the block keeps its name, attributes and markup.
Translating the display text into the site's language
(`wordpresshx-khj.1.9`) then moved the code ratio from 0.69 to 0.76 to 0.71
to 0.77: `tr` and `trn`, with their imports and one translator comment,
cost the Haxe side 77 tokens, and the twin's `__`, `esc_html__`, `_x` and
`_n` calls cost it 78, but the Haxe side is the smaller base. (A comment
counts no tokens in PHP; in Haxe, `{comment: "..."}` is an argument.)
Translating the recipe card's edit view too (`wordpresshx-khj.1.9`, the
editor part) kept the code ratio at 0.80 to 0.86: `tr` and `trn` cost the
Haxe edit view 43 tokens, and the twin's `__`, `_n` and `sprintf` in
`src/recipe/index.js` cost it 48. The card's block row went from 1.09 to 1.13
to 1.07 to 1.11.
One `import.hx` for each lane (`wordpresshx-khj.1.72`) took the code ratio
from 0.80 to 0.86 to 0.71 to 0.76. The markup and editor modules lost their
import lines, the plugin's own classes among them, which Haxe finds in the
parent package; `Site.hx` imports each lane with one wildcard; and
`Kitchen.hx` imports `wordpresshx.api.*` and `wordpresshx.I18n.*`. The Haxe
import lines went from 317 tokens on 37 lines to 100 tokens on 12, against
the twin's 114 on 22. The recipe card block went from 1.08 to 1.11 to 0.82
to 0.85, the settings page from 0.45 to 0.47 to 0.39 to 0.40, and "Plugin
declaration", which now holds the two `import.hx` files, from 49 to 130
tokens. The generated plugin did not change: its PHP, JavaScript and ZIP are
byte-identical.
Using WordPress's `ToggleControl` switch for the vegetarian flag on both
sides, instead of a button whose text says yes or no
(`wordpresshx-sdk-plan.7.7`), kept the code ratio at 0.71 to 0.76 and took the
recipe card block from 0.82 to 0.85 to 0.83 to 0.86: the switch costs 6 fewer
tokens than the button in Haxe and 11 fewer in the twin, which also drops the
button's `variant` and `isPressed`.
Announcing the changed counts to screen readers in the edit views
(`wordpresshx-sdk-094`, and `wordpresshx-sdk-095` for the twin) kept the code
ratio at 0.71 to 0.76.
The link of each post in the answers of the post routes (`wordpresshx-b9wz`)
cost the twin 10 tokens and Haxe none, since `Post` has it, and took the
ratio to 0.70 to 0.75. The date of each post (`wordpresshx-39j3`) cost it 25
more, and kept that ratio. When `Posts.find` and `Posts.list` took the place of two
shorter reads and the date became a `PostDate` (`wordpresshx-nz7j`,
`wordpresshx-ssqf`), Haxe needed 17 more tokens and the twin 2 fewer, which kept the ratio at 0.70 to 0.75.
The author, parent, menu order and last change of each post (`wordpresshx-gpzp`) cost
the twin 32 tokens and Haxe none, since `Post` has them, and took the ratio to 0.69 to 0.74.
The project files lost 8 tokens on 3 lines on 2026-12-25, when `package.json` stopped
naming `@wordpress-hx/cli`, which npm cannot install; the ratios of the code did not change.
The epic `wordpresshx-khj.1` tracks the work to make Haxe clearly shorter.

What the built plugins cost a site (size, work per request, time) is on its
own page, [What Recipe Cards costs](costs.md).

## The twin

[`recipe-cards-php/`](recipe-cards-php) is an ordinary WordPress plugin with
the slug `recipe-cards`. The intent was to write it the way an experienced
WordPress developer would write it today:

| File | What it does |
| --- | --- |
| `recipe-cards.php` | The plugin header, and `require_once` of the five files below. |
| `includes/hooks.php` | The `init` action, which marks the kitchen open for the request, and the `the_title` filter, whose " (recipe)" suffix is translated with `_x`. |
| `includes/rest-api.php` | `register_rest_route` for the public `convert/<grams>` route (a JSON-schema `integer` argument, so WordPress validates and casts it), the public `card` route (the two settings, read with `get_option` and their defaults), and the `kitchen` route (a `permission_callback` that checks `edit_posts`). |
| `includes/rest-posts.php` | Three routes that read WordPress, each answering posts as `{id, type, status, title, slug, link, date, authorId, parentId, menuOrder, modified}` objects (`post_data`). `latest` (public): `get_bloginfo( 'name' )` and `get_posts` for the five newest published posts. `drafts` (`edit_posts`): `get_posts` for two drafts with `perm => 'editable'`, so WP_Query keeps other authors' drafts only for users who can edit them. `posts/<id>` (public): `get_post`, then an allow-list of the types `post` and `page` and the five core statuses, and `'publish'` or `current_user_can( 'read_post', $id )`, as the core REST posts endpoint decides; otherwise a 404 `WP_Error` with the core endpoint's code `rest_post_invalid_id`. The answers go through `rest_ensure_response`. |
| `includes/block.php` | `register_block_type` from the built `block.json`. |
| `src/recipe/block.json` | The block metadata, with `"render": "file:./render.php"`. |
| `src/recipe/index.js` | The edit view in JSX, built with `@wordpress/scripts` 31.5.0 from the committed `package-lock.json`, its text translated with `__`, `_n` and `sprintf` from `@wordpress/i18n` (block.json names the text domain). |
| `src/recipe/render.php` | The front end, with `get_block_wrapper_attributes` and `esc_html`, and its text translated (`_n` for the cooking time, `esc_html__` for the tag). It reads the footer and the cooking-time setting with `get_option` and their defaults, because the settings are registered only in the admin. |
| `includes/settings.php` | Settings > Recipe Cards with the Settings API: `register_setting` with defaults and sanitize callbacks, `add_settings_field` for the text field and the checkbox, and the intro with the saved values escaped. Its page and menu titles, labels and intro text are translated (`__` and `esc_html__`). `options.php` checks the nonce and the capability. |
| `uninstall.php` | Deletes the two options when a site owner deletes the plugin, on every site of a network (`get_sites`, `switch_to_blog`, `delete_option`). Added with `wordpresshx-khj.1.9`, when the Haxe side started to delete them by default; it reads the site IDs in one query, where the generated file reads them 100 at a time and switches back also when a callback throws. |

A separate review of the twin judged it idiomatic and safe: no escaping,
nonce, permission check or sanitizing is missing. It found no golfing. The
only padding it found was `'required' => true`, the `rest_ensure_response`
wrappers, and the `type` and `default` of each `register_setting`. That
review came before `includes/rest-posts.php` and `uninstall.php`, which no
separate review has read yet.

[`recipe-cards-php-single/recipe-cards.php`](recipe-cards-php-single/recipe-cards.php)
is the same PHP in one file. The functions have a `recipe_cards_` prefix
instead of a namespace, and the include files' header comments are now
section comments. It has no `require_once`, no `use` lines and no
`__NAMESPACE__ .` before each callback name, and it needs one `ABSPATH` guard
instead of six. It uses the same block files, `package.json` and lock. Both
layouts are ordinary WordPress style; the difference between them is
136 tokens.

Both sides translate the same texts with the slug `recipe-cards` as the
text domain: the card's cooking time and tag, the settings page's title,
menu title, field labels and intro, and the title filter's suffix. Recipe
Cards writes `tr` and `trn`, and wphx writes the settings page's calls
itself; the twin writes `__`, `esc_html__`, `_x` and `_n`, with a
`translators:` comment before each text with a placeholder and before the
intro's "yes", where the Haxe side uses `tr`'s `comment` option. The
first-vertical check runs `wp i18n make-pot` on both builds and shows both
in German. The Haxe build also translates its report of a submitted value of
the wrong type, which the twin does not have.

### How the twin was kept independent

The twin is only a fair comparison if the Haxe design did not shape it. So
its author worked from a description of the behavior:

- [`examples/first-vertical/README.md`](../examples/first-vertical/README.md);
- the assertions in
  [`scripts/examples/test-first-vertical.py`](../scripts/examples/test-first-vertical.py)
  and
  [`scripts/examples/first-vertical-playwright.mjs`](../scripts/examples/first-vertical-playwright.mjs),
  and the test helpers that they run in WordPress;
- WordPress's own documentation and conventions.

The author did not open the Haxe source, then in
`examples/first-vertical/src/`, the example's configuration files, or any
build output until the twin was committed. The
counting script was written after that, in a later commit, and the twin was
not changed after the Haxe source was read. The one-file layout came later,
from the review. The order is in the Git history of this directory.

The three routes that read posts (`latest`, `drafts` and `posts/<id>`) came
later, after the Haxe example gained them. They were written the same way:
from their assertions in `test-first-vertical.py`, the posts that the helper
`first-vertical-wordpress.php` stores, the example's README, and the
`wordpresshx.api` sections of the root README (now in
[What works today](../docs/what-works.md)) and
[`packages/cli/README.md`](../packages/cli/README.md). Their author did not
open `examples/first-vertical/src/` until both layouts passed the WordPress
check and the routes were committed. The Haxe parts of the count were mapped
in the next commit.

The latest recipes block (`wordpresshx-khj.1.24`) was written the same
way, by a separate agent, after its behavior and checks were committed and
before the Haxe source of the block existed in the branch: from the README's
description, the assertions in `test-first-vertical.py` and
`first-vertical-playwright.mjs`, the German translations, and WordPress's
documentation. Its `render.php` clamps `count` to 1..100 because `get_posts`
reads 5 posts for 0 and all for -1. It passed the whole twin check in both
layouts before the Haxe block was committed. A scratch build of the Haxe
block, outside the branch, had passed before that agent started; the agent
was not given it. Running it found that the
editor check needed the theme's "Choose a pattern" modal closed on a new
page; that fix is in the check, which both builds share.

The settings changes of `wordpresshx-khj.1.6` are not independent: the
author of the Haxe change made them in the same pull request, from the
updated checks. They are the non-empty footer default and the default-on
cooking time in `register_setting`, the block and the new `card` route
reading the settings with `get_option` and the same defaults, and the page
title "Recipe Cards". They keep the twin's style: the settings are still
registered on `admin_init`, so the front end passes each default again.

The removal of `"className": false` from the twin's two `block.json` files
(`wordpresshx-khj.1.73`) is not independent either. The twin had turned off
core's generated `wp-block-recipe-cards-*` class so that its markup equalled
the wphx build's, whose render adapter did not apply
`get_block_wrapper_attributes()`. Once it did, the author of that change
removed the setting in the same pull request, so both builds keep core's
default and pass the same checks. It took 4 tokens from each block.

These inputs are not free of Haxe, though. The README names the Haxe
declarations (`Kitchen.open`, `SettingsPage.of`), and the checks compare
exact markup and messages that the Haxe build writes. The CLI README shows
part of the Haxe `latest` handler, with the names of its answer's fields.

When REST answers could hold lists and records (`wordpresshx-khj.1.23`), the
three routes changed their answers on both sides: `latest` returns the site
title and the posts, `drafts` the posts, and `posts/<id>` the post or a 404.
That change to the twin was not independent. The author of the Haxe change
wrote it, from the new assertions in `test-first-vertical.py`, after the Haxe
routes were written. The twin's routes kept their structure; only the
answers changed: a `post_data` function that maps a `WP_Post` to its five
fields, `array_map` over the posts, and a 404 `WP_Error` in place of the
`found: false` answer.

The twin's vegetarian switch (`wordpresshx-sdk-plan.7.7`) is not independent
either. When the Haxe edit view replaced its yes/no button with WordPress's
`ToggleControl`, the author of that change replaced the twin's button with a
`ToggleControl` in the same pull request, because both edit views must pass
the shared Playwright check, which now turns the switch on and off. The
twin's switch is the documented use of the component: a translated `label`,
`checked`, and an `onChange` that sets the attribute.

The `aria-live` and `aria-atomic` attributes in the twin's edit views
(`wordpresshx-sdk-095`) copy a change that the Haxe edit views got first
(`wordpresshx-sdk-094`), so they are not independent.

### Where the twin copies the Haxe build's output

In these places the twin had to produce what the Haxe build produces, where a
PHP developer might have written something a little different:

- **Markup without whitespace between tags.** The checks look for the card,
  the settings intro and the field rows as single strings. A PHP template with
  one tag per line would add newlines, so the twin writes this markup with
  `printf`.
- **`checked` and `>`.** The checkbox must end in ` checked>`. WordPress's
  `checked()` helper writes ` checked='checked'`, so the twin writes the
  attribute itself. The inputs end in `>`, not ` />`.
- **32-bit bounds on `grams`.** A value above 2147483647 must get WordPress's
  "grams must be between -2147483648 (inclusive) and 2147483647 (inclusive)".
  That is the range of a Haxe `Int`. The twin sets the same `minimum` and
  `maximum` (9 tokens).
- **The fields of a post.** The routes answer exactly the seven fields of a
  `wordpresshx.api.Post`: `id`, `type`, `status`, `title`, `slug`, `link` and `date`. A PHP
  developer might pick other fields, or return core's own REST shape.

### How we know that both do the same

On each pull request that can change a number, the `plugin-costs` job builds
both plugins, installs them in one WordPress 7.0 site and requires the same
answer from both, byte for byte:

- the public page with both blocks, the settings page, and a page without the
  plugin's blocks;
- each route: `latest`, `convert` with a good and two bad values, `card`,
  `posts/<id>`, and `kitchen` and `drafts` for a visitor and an
  administrator. One answer differs on purpose and is not compared: for a post
  that `posts/<id>` does not show, the twin gives the error code of the core
  REST posts endpoint (`rest_post_invalid_id`, "Invalid post ID."), and the
  Haxe build the generated adapter's (`wordpresshx_not_found`, "Not found.").

Until 2026-12-25 the example's own WordPress check could also run on the
twin, by hand: saving the settings, forged and missing permissions, the
blocks in the editor, the German translation, and removal. Both layouts
passed it on that day, in WordPress 7.0 with SQLite in place of MariaDB, and
their source has not changed since. The example's
check now follows the example, so it cannot run on the twin any more.

## Code that one side writes and the other does not

`python3 benchmarks/count-density.py --scope` counts these.

**Hand-written in the twin, generated by wphx or done by the SDK on the Haxe
side.** These are part of the cost that Haxe saves, not extra scope in the
twin:

| Code | Tokens |
| --- | ---: |
| `defined( 'ABSPATH' ) \|\| exit;` in the main file (wphx writes the same guard) | 7 |
| A `current_user_can` check at the top of the settings page callback (wphx writes the same check) | 12 |
| `$schema` in `block.json` (wphx writes it too) | 4 |
| In `posts/<id>`, the allow-list of types and statuses and the `read_post` check; in `drafts`, `'perm' => 'editable'` (`Posts.find` and `Posts.list` in `wordpresshx.api` do these) | 58 |
| `post_data`, the eleven fields of a post (`wordpresshx.api.Post` is that record) | 110 |
| The 404 `WP_Error` of `posts/<id>` (the generated adapter answers 404 for a `Null<Post>` handler that returns null) | 23 |

The other five `ABSPATH` guards (35 tokens) exist only because the twin has
several files. The one-file layout shows that cost with the rest of the
layout.

**Only one side has it.** These are real differences of scope or choice:

| Only in the twin | Tokens |
| --- | ---: |
| The edit view's `variant="secondary"` on the "Add 5 minutes" button, and the `__next40pxDefaultSize` and `__nextHasNoMarginBottom` flags on its `TextControl` | 5 |
| `sanitize_text_field` in the footer sanitizer, which also removes tags and line breaks | 6 |
| `'required' => true` on `grams` | 4 |

| Only in the Haxe source | Tokens |
| --- | ---: |
| The typed route answers `Conversion` and `KitchenStatus` | 25 |
| The typed route answer `CardInfo` | 15 |
| The typed route answer `LatestPosts`, the site title and the posts | 18 |
| CSS class names on the edit view's elements, and a placeholder | 17 |
| The named constants `LATEST_COUNT` and `DRAFT_COUNT` (the twin writes `5` and `2`) | 14 |

The attribute class used to have a 36-token constructor that only set its
`final` fields. Since `wordpresshx-khj.1.5`, each field's initializer gives
the attribute's type and default, and the class needs no constructor.

Removing the twin's 15 tokens of its own scope, or the 17 tokens of class
names and placeholder in the Haxe edit view, moves the code ratio by about
0.01 either way: 0.69 to 0.75 across both layouts.


The typed route answers are part of what makes a route typed, so they stay
in the count. Before `wordpresshx-khj.1.23`, the three routes that read posts
needed three single-use answer records (`LatestPosts`, `DraftSummary` and
`PostSummary`, 65 tokens), because a REST answer could not be a list or a
`Post`. Now `drafts` returns `Array<Post>` and `posts/<id>` returns
`Null<Post>`; `LatestPosts` remains, as a record of the site title and an
`Array<Post>`.

## Run it

[costs.md](costs.md#repeat-it) has the command that builds both plugins,
requires the same answers from them and measures what each costs.

The count needs only Python 3 and Git:

```sh
python3 benchmarks/count-density.py           # the tables below
python3 benchmarks/count-density.py --files   # also each file, part and exclusion
python3 benchmarks/count-density.py --scope   # the code-one-side-has tables above
python3 benchmarks/count-density.py --json
python3 benchmarks/count-density.py --model-tokens   # needs: python3 -m pip install tiktoken
python3 benchmarks/count-density.py --self-test
```

`scripts/check-repository.sh` runs the self-test and the count. So CI fails
if a file of either side is added or removed without a place in the script's
file table, or if a declaration or section that the table names is renamed.
It does not check the numbers on this page.

## How it counts

[`count-density.py`](count-density.py) describes its rules in its docstring.
In short:

- One lexical tokenizer counts Haxe, PHP, JavaScript with JSX and JSON. A
  token is a name, a number, a string, an operator or a punctuation mark.
  Comments and whitespace are not tokens.
- Markup counts the same in HXX, in JSX and in HTML inside a PHP string: `<`,
  the tag name, each attribute name, `=`, each quoted value, braces, `/`, `>`,
  and each word and punctuation mark of text. So neither side gets markup for
  one token. Quotes and `//` in markup text are text. A regular expression's
  `(?P<grams>` is not markup.
- The plugin header of the main PHP file is a comment, but WordPress reads it
  as configuration. Each header line counts 3 tokens: the key, the colon and
  the value. (The same member in JSON counts 3, or 4 with its comma.)
- A line counts when a token is on it.
- Each file belongs to one capability. `Site.hx` and `Kitchen.hx` declare
  several capabilities, so the script splits them by named declaration (for
  example `hooks: [...]` or `function convert`). The three `Rest.get(...)`
  entries of the routes that read posts are picked out of `routes: [...]` by
  their handler. The one-file twin is split by its section comments.
- "WordPress data API" is the three routes that read posts, from the route
  declaration to the answer: in Haxe, their `Rest.get` entries, handlers,
  answer types, count constants and the `wordpresshx.api.*` import; in the
  twin, `includes/rest-posts.php` or its section in the one file.
- Each lane's `import.hx` (`src/recipe/cards/markup/import.hx` and
  `src/recipe/cards/editor/import.hx`) holds the imports of every module of
  its package. They serve several capabilities, so they count in "Plugin
  declaration", which is code; so do `Site.hx`'s wildcard imports of the two
  lanes. They are not configuration: they are Haxe code that the author
  owns, though `wphx new plugin` writes them; Recipe Cards keeps them as
  written, except the editor file's React imports, which its block views do
  not use. The result at the top of this page and
  [Measured numbers](#measured-numbers) give the blocks with an even share
  of them too.
- Not counted: lock files, `.wphx/` (wphx writes it), ignore files and build
  output. The script lists each exclusion in this directory with its reason.

## Measured numbers

Measured on 2026-12-23 with the sources in this directory (the Haxe source was
then in `examples/first-vertical`), after REST answers could hold lists and records
(`wordpresshx-khj.1.23`), settings became a class whose fields are the
options, Recipe Cards started to read them (`wordpresshx-khj.1.6`), the
twin gained the `uninstall.php` that matches the generated one
(`wordpresshx-khj.1.9`), the block moved into `WordPress.plugin`
(`wordpresshx-khj.1.8`), and both sides translated their display text, on
the server and in the card's edit view (`wordpresshx-khj.1.9`), and both
sides gained the latest recipes block
(`wordpresshx-khj.1.24`), and the twin's blocks kept core's generated class
once wphx applied the block wrapper attributes too (`wordpresshx-khj.1.73`),
and the Haxe side got one `import.hx` for each lane and wildcard imports
(`wordpresshx-khj.1.72`).
"Ratio" is Haxe divided by twin: below 1.00 means Haxe needs less. "Files"
is the twin as written; "one file" is the one-file layout.

| Capability | Haxe tokens | Twin, files | Ratio | Twin, one file | Ratio |
| --- | ---: | ---: | ---: | ---: | ---: |
| Action and filter | 106 | 93 | 1.14 | 78 | 1.36 |
| REST routes | 169 | 270 | 0.63 | 242 | 0.70 |
| WordPress data API | 183 | 453 | 0.40 | 415 | 0.44 |
| Dynamic block | 457 | 553 | 0.83 | 534 | 0.86 |
| Block with loaded data | 339 | 332 | 1.02 | 332 | 1.02 |
| Settings page | 213 | 549 | 0.39 | 526 | 0.40 |
| Plugin declaration | 130 | 51 | 2.55 | 23 | 5.65 |
| Project config | 157 | 77 | 2.04 | 77 | 2.04 |
| **Code (all but config)** | **1597** | **2301** | **0.69** | **2150** | **0.74** |
| Total (with config) | 1754 | 2378 | 0.74 | 2227 | 0.79 |

| Lines | Haxe | Twin, files | Ratio | Twin, one file | Ratio |
| --- | ---: | ---: | ---: | ---: | ---: |
| WordPress data API | 19 | 87 | 0.22 | 79 | 0.24 |
| Block with loaded data | 42 | 55 | 0.76 | 55 | 0.76 |
| Code (all but config) | 197 | 429 | 0.46 | 400 | 0.49 |
| Total (with config) | 255 | 456 | 0.56 | 427 | 0.60 |

Import lines are in the totals: 100 tokens on 12 lines in Haxe, 116 tokens
on 22 lines in the twin as written, and 67 tokens on 9 lines in the one-file
layout. On the Haxe side, 63 of those tokens are the two `import.hx` files
(23 in the markup package's, 40 in the editor package's).

`count-density.py` also prints an even split: the two `import.hx` files and
`Site.hx`'s two wildcard imports (18 tokens) divided evenly among the modules
of the package each one serves, instead of counted in "Plugin declaration".
Then the recipe card block is 492 tokens (0.89 and 0.92), the settings page
224 (0.41 and 0.43) and the block with loaded data 374 (1.13).

"REST routes" is the `convert`, `card` and `kitchen` routes. The `card`
route came with `wordpresshx-khj.1.6`: in Haxe its `Rest.get` entry, its
handler and its answer type `CardInfo`; in the twin its
`register_rest_route` call and callback. "Dynamic block" includes reading
the two settings in the render function; "Settings page" includes the
settings class and, in the twin, `uninstall.php`. Each row includes its
translation calls; the `wordpresshx.I18n.*` import of `Kitchen.hx`, the
two `import.hx` files and `Site.hx`'s imports count in "Plugin declaration".

"Project config" is `wordpress-hx.json`, `package.json` and `.haxerc` on the
Haxe side, and `package.json` in the twin. So "Total (with config)" compares
the unedited files that `wphx new` wrote (`wordpress-hx.json` alone is 103
tokens) with a `package.json` written and trimmed by hand.

The rows per capability depend on where each file's overhead is counted. In
the twin as written, each include file carries its own `<?php`, namespace and
guard, which count toward that file's capability. In the one-file layout they
are counted once, in "Plugin declaration". So the action and filter row is
1.14 against the files and 1.36 against one file.

## How much the counting rule matters

The default rule counts a string as one token, but each part of a dotted name
as a token: the hook `'init'` is 1 token in PHP, and `Hooks.init` is 3 in
Haxe. Haxe imports name full package paths, such as
`import wordpress.hx.gutenberg.block.*;` (11 tokens), against
`import { useBlockProps } from '@wordpress/block-editor';` (7 tokens). Since
each lane has one `import.hx`, the Haxe side writes such a line once for its
package, not once in each module, and its import lines (100 tokens) are
fewer than the twin's (116 tokens, or 67 in one file).

The same files under other rules (`count-density.py` prints this table):

| Counting rule | Code: files | Code: one file | Total: files | Total: one file |
| --- | ---: | ---: | ---: | ---: |
| Tokens (the default rule) | 0.69 | 0.74 | 0.74 | 0.79 |
| Non-whitespace characters | 0.55 | 0.57 | 0.59 | 0.61 |
| Dotted names as one token | 0.61 | 0.66 | 0.66 | 0.70 |
| Tokens without import lines | 0.69 | 0.72 | 0.73 | 0.77 |

The "WordPress data API" row under the same rules is 0.40 and 0.44 in tokens,
0.27 and 0.28 in characters, 0.38 and 0.42 with dotted names as one token,
and 0.40 and 0.42 without import lines (files, then one file). The
"Settings page" row is 0.39 and 0.40 in tokens, 0.28 and 0.27 in characters,
0.35 and 0.37 with dotted names as one token, and 0.39 and 0.40 without
import lines. The "Block with loaded data" row is 1.02 in tokens, 0.91 in
characters, 0.92 with dotted names as one token, and 1.11 without import
lines.

Of these rules, the default one is the least favorable to Haxe. We keep it so
that the result can be compared with NextJsHx's 1.72, which used the same kind
of token count.

## What a language model reads

The tokens above are names, operators and strings. A language model splits
text in another way, and pays for each piece, indentation and comments too.
`--model-tokens` counts the same files with o200k_base, a public tokenizer of
OpenAI. Counted on 2026-12-26 with tiktoken 0.14.0:

| Model tokens | Haxe | Twin, files | Ratio | Twin, one file | Ratio |
| --- | ---: | ---: | ---: | ---: | ---: |
| **Code as written** | **2947** | **5035** | **0.59** | **4831** | **0.61** |
| **Code without comment lines** | **1771** | **3979** | **0.45** | **3810** | **0.46** |
| Action and filter | 116 | 146 | 0.79 | 128 | 0.91 |
| REST routes | 186 | 551 | 0.34 | 521 | 0.36 |
| WordPress data API | 174 | 862 | 0.20 | 814 | 0.21 |
| Dynamic block | 552 | 882 | 0.63 | 859 | 0.64 |
| Block with loaded data | 376 | 498 | 0.76 | 498 | 0.76 |
| Settings page | 232 | 901 | 0.26 | 913 | 0.25 |
| Plugin declaration | 135 | 139 | 0.97 | 77 | 1.75 |
| Project config | 354 | 237 | 1.49 | 237 | 1.49 |

The rows below the first two leave comment lines out. The ratio is better for
Haxe than in lexical tokens, because WordPress names are long and its PHP
style puts each array member on its own indented line.

**What this does not say:**

- An agent also reads instructions. The `AGENTS.md` that `wphx new plugin`
  writes for this plugin is 1,231 tokens, and the seven pages of the guide are 329
  to 1,516 tokens each. An agent reads the pages for the code that it writes;
  with all seven, the instructions are 6,297 tokens. The code as written is
  2,088 tokens shorter than the twin, so on this small plugin an agent that
  read every page has to read all of the code four times before the
  instructions have paid for themselves. They keep their size when the plugin
  grows.
- An agent without WordPressHx can read instructions too. WordPress's
  [agent skills](https://github.com/WordPress/agent-skills) for plugins, REST
  routes, blocks and PHPStan were 4,453 tokens on the same day, and 10,812
  with their reference files.
- An agent spends most of its tokens on its own answers, on repairs and on
  the output of tools. Nobody has measured those here.
- Other models split text in other ways, and one small plugin is not a
  general result.

## What the numbers mean

- **Haxe saves the most where WordPress needs registration code.** The
  settings page needs less than half the tokens (0.39 to 0.40): the settings
  class (each field a setting, its initializer the default) and one
  `SettingsPage.of` entry replace `register_setting`, `add_settings_section`,
  `add_settings_field`, the field callbacks and the page callback, and the
  option names, slug and capability are derived. Deleting the options when
  the plugin is deleted costs the twin an `uninstall.php` of 84 tokens and
  the Haxe side nothing. The twin also writes each
  default again where the front end reads it, a shape the author of the Haxe
  change chose when the twin gained those reads. The routes need 0.63 to
  0.70. Each route is one line,
  `Rest.get("/convert/{grams}", Public, Kitchen.convert)`: the handler's
  typed parameter gives the path pattern and the argument schema, and the
  namespace is the plugin's own. Before `wordpresshx-khj.1.7` each route
  repeated its namespace and wrote the pattern as a PCRE, and the routes
  needed 0.78 to 0.87.
- **The typed WordPress API is less than half as long as raw WordPress PHP
  (0.40 to 0.44), and less than a third in characters (0.27 to 0.28).** The three
  `Rest.get` entries need 41 tokens against 101 for the twin's three
  `register_rest_route` calls. Each handler is one line: `Posts.list` and
  `Posts.find` return `Post` records, which the route sends as they are. The
  twin maps each `WP_Post` to its fields (`post_data`, 110 tokens) and writes
  the 404 itself (23 tokens). `Posts.find` and `Posts.list` also apply the
  type and status allow-list, the `read_post` check and `perm` inside the
  SDK, where the twin writes them (58 tokens). The Haxe side spends 18 tokens
  on `LatestPosts`, 14 on the named count constants and 7 on its one
  import, `wordpresshx.api.*`. Before `wordpresshx-khj.1.23` the row was 0.90 to 0.97: three
  single-use answer records, and the code that filled them from the posts,
  were most of the difference. Characters favor Haxe because the WordPress
  names are long: `$post->post_status`, `'permission_callback'`,
  `rest_ensure_response`.
- **The recipe card block costs less in Haxe (0.83 to 0.86), or about the
  same with its share of the shared imports (0.89 to 0.92).** Until each
  lane had one `import.hx`, its import lines cost 103 tokens more than in the
  twin and the row was 1.08 to 1.11; without import lines on either side it
  is 0.89 to 0.93. The attribute class (30 tokens, down from 81 with its
  former constructor) is now shorter than the same attributes in
  `block.json` (40 tokens). `EditAttributes.set(props, {dish: next})`
  (12 tokens, down from 14 for the selector form) is still longer than
  `setAttributes( { dish: value } )` (8 tokens).
- **The block with loaded data costs about the same (1.02, or 1.13 with its
  share of the shared imports).** See the result above: more declared pieces
  against a short `get_posts` loop in `render.php`. It has fewer lines (42
  against 55).
- **Fewer lines is not less code.** Haxe has 0.46 to 0.49 times the twin's
  code lines but 0.69 to 0.74 times its tokens, because the WordPress PHP
  style puts each array member and argument on its own line.
- **Layout and style move the result as much as the language.** Putting the
  twin's PHP in one file moves the code ratio from 0.69 to 0.74. Removing the
  edit-view and sanitizer differences moves it by about 0.01. Changing the
  counting rule moves it to between 0.55 and 0.72. Where the shared
  `import.hx` files are counted moves single rows, not the code total.
- **Tokens do not measure safety.** The same Haxe code also gets compile-time
  checks that the twin does not have: misspelt hooks, missing permissions,
  route parameters that do not match the path, and render functions that do
  not match the block's attributes are compile errors (see
  [Why WordPressHx](../docs/why-wordpresshx.md)). The twin finds the same
  mistakes only at run time, or never. That is a real advantage, but it is
  not "less code".

## Not covered

- **One small plugin.** Recipe Cards uses each capability once, and the data
  API in three small routes. A plugin with many routes, settings or blocks
  could change the ratios in either direction.
- **One twin, by one author, in two layouts.** Another developer could write
  a shorter or longer twin. No linter (PHPCS with WPCS, ESLint) was run on it,
  and no separate review has read the routes that read posts. Their current
  answers were written by the author of the Haxe change, not independently
  (see [How the twin was kept independent](#how-the-twin-was-kept-independent)).
- **The twin's editor, German text and removal are not checked any more**
  ([How we know that both do the same](#how-we-know-that-both-do-the-same)).
  CI does not build the one-file layout; it only counts it.
- **Only authored code is counted**, not reading time, compile time, or how
  often a change breaks something. [costs.md](costs.md) has the size of the
  generated plugin.
- **Translations** are on neither side.
