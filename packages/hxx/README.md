# HXX source module

The supported renderer is [Server HXX](#server-hxx), below: it escapes each value by its position, and compiles `<if>` and `<for>`. This first section describes an earlier prototype of the parser, which is kept as evidence.

This directory is the compile-time HXX source boundary inside the single `wordpress-hx` Haxelib. SDK-080 contains an evidence prototype, not the supported production renderer: it proves that canonical Haxe 4 inline markup can pass through an internal parser adapter, retain useful source spans, type embedded expressions/props/children/slots/closed spreads, reject target leakage, and disappear from emitted PHP and JavaScript artifacts.

The exact parser closure is [`dependency-lock.json`](dependency-lock.json). It pins `tink_hxx` 0.25.1 and all five selected transitives from the upstream tag's own scoped Lix files. Haxelib artifacts are content-hashed; Git inputs are commit-and-tree pinned. The package-local `.haxerc` and `haxe_libraries/*.hxml` forbid global `haxelib dev`, floating ranges, and sibling paths.

The same lock pins the Reflaxe archive used for PHP generation. Haxelib
published different files under `4.0.0-beta` on December 27, 2026. The
locked ZIP matches [the upstream sources](https://github.com/SomeRanDev/reflaxe/tree/418aafbfac433d0749a652c800bb8a4d4f9f4cb1).
Run `python3 packages/hxx/scripts/verify-dependency-lock.py` from the
repository root to check the downloads, including the exact ZIP bytes.

Only `tink.hxx.Parser` and its positioned syntax types are consumed inside `wordpress.hx.hxx._internal.HxxParserAdapter`. No Tink type is public. The prototype component catalog (`Panel`, `Inline`, `ServerFragment`, and `BrowserWidget`) is deliberately neutral evidence data and is not a WordPress SDK API. SDK-081 replaces the serialized evidence plan with the generic `reflaxe.php` typed markup IR plus WordPress adapters; SDK-032 owns the Genes browser lowering.

The server and browser entry points return distinct evidence-only result types. Their committed snapshots must have the same target-neutral semantic digest and relative spans, while target-only components fail closed. The generated-output scan rejects parser, Coconut, VDOM, registry, and template-resolver leakage.

Run the complete gate with:

```bash
bash packages/hxx/scripts/test.sh
```

The gate requires Haxe 4.3.7, npm package Lix 15.12.4 (whose CLI reports 15.12.2), PHP with `mbstring`, Node, Git, network access for clean dependency materialization, and formatter 1.18.0. The stock Haxe PHP evidence carrier embeds its installed standard-library root in source comments, so its evidence digest normalizes only that exact Haxe 4.3.7 prefix and rejects any other absolute source marker. `for`, `switch`, `let`, nested markup inside expressions, native output lowering, full HTML/ARIA typing, and output-context escaping remain intentionally outside this parser-decision prototype and fail explicitly or remain owned by later beads.

## Server HXX

A server (PHP) build that adds `--macro wordpress.hx.hxx.ServerHxx.enable()`
lets a function declared to return `ServerMarkup` return markup directly.
The declared return type is the HXX context; markup elsewhere is a compile
error:

```haxe
public static function page(pageClass:String, title:String, detailsUrl:ValidatedUrl):ServerMarkup {
	return <main class={pageClass}><h1>{title}</h1><a href={detailsUrl}>Open task</a></main>;
}
```

reflaxe.php compiles it to one PHP string expression. The HTML structure is
static, and each interpolated value goes through the WordPress function for
its position:

```php
public static function page(string $pageClass, string $title, string $detailsUrl): string {
	return '<main class="' . \esc_attr( $pageClass ) . '"><h1>' . \esc_html( $title ) . '</h1><a href="' . \esc_url( $detailsUrl ) . '">Open task</a></main>';
}
```

| Position | Accepted value | Written as |
|---|---|---|
| element text | `String` | `esc_html` |
| element text | `Int` | its decimal text through `esc_html` |
| element text | `ServerMarkup` from another server HXX function | as is |
| element text | `BlockContent`, a dynamic block's inner content that WordPress rendered | as is |
| element text | `PostContent`, a post's content as a theme template reads it from `the_content()` | as is |
| element text | `TemplateTagHtml`, HTML of a theme's template tag, such as `get_the_posts_pagination()` | as is |
| element text | `KsesHtml<PostContentPolicy>` from `Kses.postContent` | `wp_kses_post` |
| element text | `RenderedContent`, a post's content that a plugin's loader got from `Posts.renderedContent` | as is; the plugin's generated adapter filtered it with `wp_kses_post`, or proved that WordPress rendered it |
| ordinary attribute | `String` | `esc_attr` |
| ordinary attribute | `Int` | its decimal text through `esc_attr` |
| `href`, `src`, `action`, `formaction` | `ValidatedUrl` | `esc_url` |
| `action` of a `<form>` | `FormAction<T>`, the target of a typed form (below) | `method="post"`, the URL of `admin-post.php`, and the hidden action name and nonce |
| text or a quoted attribute value written in the markup | literal | escaped at compile time |

In a dynamic block, `content.isEmpty()` checks whether WordPress passed
an empty `BlockContent`. Use it to omit a wrapper when there is nothing to
render. Whitespace and the text `"0"` both count as content.

A value in `{...}` always goes through its WordPress function at run time,
even a constant, so `{"Fish &amp; Chips"}` renders like the same string in a
variable (`esc_html` does not encode an existing reference twice).

`ServerMarkup`, `ValidatedUrl`, and `KsesHtml` have no constructor and no
conversion from `String`; only the compile-time macros create them.
`BlockContent`, `PostContent`, `TemplateTagHtml` and `RenderedContent` have none either: generated WordPress PHP
passes them in: a plugin's adapters, and a theme's template reader,
which also makes a `ValidatedUrl` at run time for a post's permalink and the
home URL, with the URL rule below. Outside markup, a plugin's loader gives its record a
`String` as a `ValidatedUrl`, and the generated adapter checks it with that rule.
`Markup.empty()` is markup that renders nothing (an empty
`ServerMarkup`), for a function that has nothing to show, such as a dynamic
block's render function. That
holds for programs reflaxe.php compiles, because reflaxe.php rejects every
member Haxe marks `:has_untyped`, refuses every `cast` or inlined function that
would give a `String` one of these types, in a record or a default too, refuses
markup with a trusted child or link in an `inline` function (make that function
not inline), and
rejects native extern calls used as values unless they are declared to
return `String`. Untrusted macros and libraries that replace SDK modules
are outside the claim (ADR-012).

Every `ValidatedUrl` passes one URL rule
(`wordpress.hx.output._internal.UrlRule`; ADR-012, amendments of 2026-12-18,
2026-12-21 and 2026-12-24). The URL:

- starts with `https://`, `http://`, `mailto:`, `tel:` or `sms:` (in any
  letter case), a single `/` (not `//`), `?` or `#`, or is a PHP file such as
  `index.php?p=3`. Another relative URL, such as `recipes/`, is refused:
  `esc_url` writes `http://` before it;
- holds only spaces and the bytes that WordPress's `esc_url` keeps: letters,
  digits, `-~+_.?#=!&;,/:%@$|*'()[]`, and every byte from 0x80. So a tab, a
  line break or other control character, a backslash, `"`, `<`, `>`, `{`,
  `}`, `^` and a backquote are refused. `esc_url` writes a space as `%20`.
  The host of an `http(s)` URL has no space;
- holds no `%0a` or `%0d` (in any letter case), which `esc_url` deletes;
- holds no `&#`, which starts a character reference that a browser
  decodes, and no `&amp;#`, which the `esc_url` of WordPress 6.8 and
  earlier turns into `&#`;
- is at most 8,192 bytes long, counted with any white space around it.

For a link starting with `#`, `?` or a PHP filename, write a colon as
`%3A`, as in `#part%3Aone` or `?at=10%3A30`. WordPress keeps a raw colon
only if `/?` comes before the first one, as in `index.php/?at=10:30`.
A path such as `/posts/10:30` can keep its colon.

At run time, spaces, tabs and line breaks around a URL are taken away
first, and markup prints exactly the rest. In a literal they are an error.

A `mailto:`, `tel:` or `sms:` URL is for the `href` of an `<a>`. In `src`,
`action` and `formaction` the PHP writes `""` for it, and a literal is error
`WPXHXX2024`.

`esc_url` and the browser cannot turn such a URL into a link to another
site or another scheme. Without the rule, `esc_url` deletes the `"` of
`/"/other.test/x` and the `%0a` of `/%0a/other.test/x`, and the browser
decodes the `&#47;` of `/&#47;other.test/x`, so each becomes the
protocol-relative `//other.test/x`. Two things are outside the rule, as for
any plugin's escaped URL: a `clean_url` filter, which can return any URL,
and a plugin that adds names to WordPress's list of entity names
(`$allowedentitynames`), which can make a browser decode a reference such
as `&sol;`. WordPress can still change a link before it checks it.
For example, `esc_url` rewrites `;//` to `://`, so `#a;//b` still gives an empty link.

A URL literal, in `Url.literal` or in a URL attribute, is checked at
compile time. A refused literal is error `WPXHXX2021` at the literal, which
names the wrong start, or else the first refused byte or sequence, and one
fix. The message quotes the literal as a Haxe string:

```text
WPXHXX2021 URL literal "/\"/other.test/x" contains " at byte 2, which the URL rule refuses; write it as %22
```

Three kinds of `ValidatedUrl` are made at run time, and checked there: a link
in the result of a plugin's loader, the URL of one of a plugin's own admin screens, from WordPress's `admin_url()`
(`SettingsPage.url`, `PostTypes.listUrl` and `PostTypes.newUrl` in the
WordPressHx project API), and a theme template's permalink and home URL
(`WordPress.theme`). The generated PHP keeps such a URL only when it passes
the same rule, and gives `""` otherwise (`CheckedUrl.of` writes the rule's
pattern into markup, and wphx into the theme's reader).

Markup can choose between branches and repeat a body for each item of a
list:

```haxe
public static function list(heading:String, titles:Array<String>, remaining:Int, showDone:Bool):ServerMarkup {
	return <section class="todo-list">
		<h2>{heading} ({remaining} left)</h2>
		<if {remaining == 0}>
			<p class="empty">All done</p>
		<else>
			<ul>
				<for {title in titles}>
					<li class="todo" data-title={title}>{title}</li>
				</for>
			</ul>
		</if>
		<if {showDone}><a href="/todos?view=done">Show done</a></if>
	</section>;
}
```

`<if {condition}>` takes a `Bool` and may have `<elseif {...}>` and
`<else>` branches; without `<else>` it writes nothing when the condition is
false. `<for {name in list}>` takes an `Array<String>`, an
`Array<Int>`, or a list of records, and binds `name` to each item in its body; loops
may nest. The
expression forms `{if (c) a else b}` and `{for (x in list) x}` cover the
simple cases, with each branch or body value escaped by its own type; they are
not full equivalents of the tags (an `else if` chain is typed as one Haxe
value, and an `if` without `else` inside `{for}` is rejected), so use
`<if>`/`<elseif>` and `<for>` for anything more. Both are
checked like any other markup, so a list item in an attribute still goes
through `esc_attr` and cannot reach a URL position. A local or loop
variable named `wordpress` or `std` is rejected, because it would hide a
name the generated code uses. The PHP is still one expression, with a PHP conditional for each
`<if>` and `implode` over `array_map` for each `<for>`:

```php
public static function list(string $heading, array $titles, int $remaining, bool $showDone): string {
	return '<section class="todo-list"><h2>' . \esc_html( $heading ) . ' (' . \esc_html( (string) $remaining ) . ' left)</h2>' . ( 0 === $remaining ? '<p class="empty">All done</p>' : '<ul>' . \implode( '', \array_map( static function (string $title): string {
		return '<li class="todo" data-title="' . \esc_attr( $title ) . '">' . \esc_html( $title ) . '</li>';
	}, $titles ) ) . '</ul>' ) . ( $showDone ? '<a href="/todos?view=done">Show done</a>' : '' ) . '</section>';
}
```

A loop over a list of records reads each record's fields. A field may be
a closed enum abstract (over `String` or `Int` themselves, converting from
nothing, with literal constants and only inline methods), compared with its
constants and written as its value with an inline `toString`; the value
itself is not text (WPXHXX2040):

```haxe
enum abstract TodoState(String) {
	final Open = "open";
	final Done = "done";

	public inline function toString():String {
		return this;
	}
}

typedef TodoRow = {
	final id:Int;
	final title:String;
	final state:TodoState;
}

public static function rows(heading:String, rows:Array<TodoRow>):ServerMarkup {
	return <section class="todo-rows">
		<h2>{heading} ({rows.length})</h2>
		<if {rows.length == 0}>
			<p class="empty">Nothing yet</p>
		<else>
			<ol>
				<for {row in rows}>
					<li data-state={row.state.toString()}>{row.id}. {row.title}<if {row.state == Done}> <em>done</em></if></li>
				</for>
			</ol>
		</if>
	</section>;
}
```

Each field goes through its sink as any other value does: `row.title`
through `esc_html`, the state's value through `esc_attr` in the attribute.
The WordPress check renders it with hostile titles and with a state that
only a PHP caller could pass, which is still escaped.

### Typed forms

`<form action={target}>` with a `FormAction<Reschedule>` is a typed form: it
sends one object of the class `Reschedule`. A `wphx` plugin gets the target
from `AdminPage.action(Reschedule)` (see
[the CLI README](../cli/README.md#forms-and-actions)). Server HXX writes the
method, URL, action name and nonce, and `TypedForm` checks at compile time
that the form has exactly one control for each field of the class:

| Code | Mistake |
| --- | --- |
| `WPXHXX2060` | the form has a `method`, a control has a `formaction`, or any form holds another form |
| `WPXHXX2061` | a control's `name` is not written in the markup, or is not a field of the class; or the target's type names no class, as in a helper with a type parameter |
| `WPXHXX2062` | the control cannot send a value of the field's type, such as a hidden input for an `Int` without an `Int` value, or is disabled; a field of an abstract over `Int`, which is a record's ID, takes the controls of an `Int` |
| `WPXHXX2063` | a field has two controls, or one inside a `<for>` |
| `WPXHXX2064` | a field has no control, or only on one branch of an `<if>` |

The check reads the markup of the form itself. It does not see a control
or a form inside a `ServerMarkup` value that another function returns, so keep the
controls in the function that writes the form. Tables have `table`,
`caption`, `thead`, `tbody`, `tfoot`, `tr`, `th` and `td`, with `scope`,
`abbr`, `headers`, `colspan` and `rowspan`.

### Names for a screen reader

Two mistakes that leave a person who uses a screen reader without the
information are compile errors, in every form and not only a typed one:

| Code | Mistake |
| --- | --- |
| `WPXHXX2070` | an `<img>` has no `alt`; write `alt=""` for an image that only decorates |
| `WPXHXX2071` | an `<input>` inside a `<form>` is not in a `<label>` and has no `aria-label`, `aria-labelledby`, `title` or `id`; one of type `hidden`, `submit` or `reset` needs none, a `placeholder` does not count, and the `value` of `type="button"` does |

The compiler accepts what it cannot judge: an input outside a form, whose
label the caller may write; an input with an `id`, which a `<label for>`
elsewhere may name; and a `type` that is computed. It does not read the
words, so `alt="image"` compiles.

`HtmlGrammar` is the one element and attribute table. It rejects unknown
elements and attributes, event handler attributes, WordPress Interactivity
directives (`data-wp-*`), `style`, `srcdoc`, `srcset`, raw HTML attributes, `script`, `style`, `textarea`, embedded
documents, and other namespaces, each with a positioned compile error. The
SDK-080 parser adapter reads its element and void-element lists too.

Not lowered yet, each a compile error: `switch` and `let` blocks, `<for>`
over anything but an `Array<String>`, an `Array<Int>` or a list of records, such
as a range or an array literal of records, spreads,
components, `{import "file"}`, `$` in a quoted attribute value (HXX does
not interpolate it; use `{...}`), dynamic boolean attributes, and values
other than those in the table, such as `Float` in an attribute or as
text. reflaxe.php also requires every parameter of a static `ServerMarkup`
function to be a `String`-represented type, `Int`, `Bool`,
`Array<String>`, `Array<Int>`, a read-only record, a `typedef` of `final` `String`,
`Int`, and `Bool` fields (and closed enum abstracts, and abstracts over
`String` such as `ValidatedUrl` and `BlockContent`, each
written by its own type: `{post.link}` in `href` through `esc_url`,
`{post.content}` as it is) read as
`{card.title}`, or a list of such records (and of an instance method, a
`String`); a loop body may read only `String`, `Bool`, `Int`,
`Array<String>`, record, and list values from outside it. It rejects an extern declared to
return `ServerMarkup` (or any abstract) when its call is used as a value.

Known gaps: tink_hxx 0.25.1 decodes only named character references in
markup text, so `&#60;` is shown literally as `&#60;` rather than as `<`.
Text inside `<pre>` follows the same whitespace rule as other text.

In a `wphx` plugin project, server HXX lives in the package
`<entry package>.markup`. `wphx build` compiles that package through
reflaxe.php into the plugin's public PHP, in the plugin's own PHP namespace,
and a filter callback there can return `ServerMarkup` to WordPress (see
[the CLI README](../cli/README.md#server-hxx-in-the-markup-package)). So can a
dynamic block's render function, which WordPress calls through a generated
adapter that type-checks the block's attributes first (see
[Dynamic blocks](../cli/README.md#dynamic-blocks)), and a settings page's
intro, which the page prints above its native Settings API form (see
[Settings page intro](../cli/README.md#settings-page-intro)). The rules above
apply unchanged; a hook callback cannot take a `ServerMarkup` parameter.

Run the compile, golden, and compile-negative gate, then the WordPress 7.0
rendering gate (Docker):

```bash
bash packages/hxx/scripts/test-server.sh
bash packages/hxx/scripts/test-server-wordpress.sh
```

Both need npm Lix 15.12.4 installed globally (they call its `haxe` shim
directly, as the SDK-080 gate does). The fixture plugin is in [`fixtures/server-hxx`](../../fixtures/server-hxx).
