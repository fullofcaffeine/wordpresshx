# HXX source module

This directory is the compile-time HXX source boundary inside the single `wordpress-hx` Haxelib. SDK-080 contains an evidence prototype, not the supported production renderer: it proves that canonical Haxe 4 inline markup can pass through an internal parser adapter, retain useful source spans, type embedded expressions/props/children/slots/closed spreads, reject target leakage, and disappear from emitted PHP and JavaScript artifacts.

The exact parser closure is [`dependency-lock.json`](dependency-lock.json). It pins `tink_hxx` 0.25.1 and all five selected transitives from the upstream tag's own scoped Lix files. Haxelib artifacts are content-hashed; Git inputs are commit-and-tree pinned. The package-local `.haxerc` and `haxe_libraries/*.hxml` forbid global `haxelib dev`, floating ranges, and sibling paths.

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
| element text | `ServerMarkup` from another server HXX function | as is |
| element text | `KsesHtml<PostContentPolicy>` from `Kses.postContent` | `wp_kses_post` |
| ordinary attribute | `String` | `esc_attr` |
| `href`, `src`, `action`, `formaction` | `ValidatedUrl` | `esc_url` |
| text or a quoted attribute value written in the markup | literal | escaped at compile time |

A value in `{...}` always goes through its WordPress function at run time,
even a constant, so `{"Fish &amp; Chips"}` renders like the same string in a
variable (`esc_html` does not encode an existing reference twice).

`ServerMarkup`, `ValidatedUrl`, and `KsesHtml` have no constructor and no
conversion from `String`; only the compile-time macros create them. That
holds for programs reflaxe.php compiles, because reflaxe.php rejects every
member Haxe marks `:has_untyped`, does not lower unchecked conversions, and
rejects native extern calls used as values unless they are declared to
return `String`. Untrusted macros and libraries that replace SDK modules
are outside the claim (ADR-012). A URL
literal in a URL attribute or in `Url.literal` must start with `https://`,
`http://`, a single `/`, or `#`, and must not contain whitespace, control
characters, or a backslash.

`HtmlGrammar` is the one element and attribute table. It rejects unknown
elements and attributes, event handler attributes, WordPress Interactivity
directives (`data-wp-*`), `style`, `srcdoc`, `srcset`, raw HTML attributes, `script`, `style`, `textarea`, embedded
documents, and other namespaces, each with a positioned compile error. The
SDK-080 parser adapter reads its element and void-element lists too.

Not lowered yet, each a compile error: `if`/`for`/`switch`/`let` blocks,
spreads, components, `{import "file"}`, `$` in a quoted attribute value
(HXX does not interpolate it; use `{...}`), dynamic boolean attributes, and
values other than those in the table, such as `Int` text. reflaxe.php also
requires every parameter of a `ServerMarkup` function to be
`String`-represented, and rejects an extern declared to return
`ServerMarkup` (or any abstract) when its call is used as a value.

Known gaps: tink_hxx 0.25.1 decodes only named character references in
markup text, so `&#60;` is shown literally as `&#60;` rather than as `<`.
Text inside `<pre>` follows the same whitespace rule as other text.

Run the compile, golden, and compile-negative gate, then the WordPress 7.0
rendering gate (Docker):

```bash
bash packages/hxx/scripts/test-server.sh
bash packages/hxx/scripts/test-server-wordpress.sh
```

Both need npm Lix 15.12.4 installed globally (they call its `haxe` shim
directly, as the SDK-080 gate does) and `haxelib install reflaxe
4.0.0-beta`. The fixture plugin is in [`fixtures/server-hxx`](../../fixtures/server-hxx).
