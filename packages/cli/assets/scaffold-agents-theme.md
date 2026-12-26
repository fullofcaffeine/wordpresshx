# Working on {{NAME}}

`wphx new theme {{SLUG}}` wrote these instructions for coding agents, for `wphx` {{VERSION}} and the WordPress profile `{{PROFILE}}`. The file is yours: no command changes it.

This is a classic WordPress theme written in Haxe with WordPressHx. The `wphx` command checks the Haxe and generates ordinary PHP templates, `functions.php`, `style.css` and a theme ZIP. Edit only the Haxe and `assets/`: a build replaces everything in `build/` and `dist/`.

## The loop

1. Change the Haxe in `src/`, or the CSS in `assets/`.
2. Run `wphx check --json` after each small change. It writes no files. Repair the first error, then run it again.
3. Run `wphx test` when you changed plain logic. It runs `test/**/*Test.hx` without WordPress, so a test cannot call the markup package.
4. Run `wphx build` when the task is done. It checks everything again, then writes `build/wordpress/{{SLUG}}/` and `dist/{{SLUG}}.zip`.
5. `wphx dev --services=none` rebuilds on each save. Plain `wphx dev` does not activate a theme in its WordPress yet: to look at the theme, upload the ZIP in Appearance > Themes of a WordPress site.

`wphx check --json` prints one JSON object per line. An error is the line with `"event": "diagnostic"`; its `payload.diagnostic` looks like this:

```json
{
  "code": "WPHX8015",
  "source": {"path": "src/{{PATH}}/Site.hx", "origin": "project", "line": 21, "column": 17, "endLine": 21, "endColumn": 23},
  "problem": "The template slot `Archiv` is not one of `Index`, `Single`, `Page`, `Archive`, `FrontPage`, `Search` and `NotFound`.",
  "remediations": ["Rename `Archiv` to `Archive`."],
  "reference": "https://github.com/fullofcaffeine/wordpresshx/blob/main/packages/cli/README.md#wphx8015"
}
```

- `source` is where to edit. `WPHX3400` has none: it is about PHP, in a template that you wrote in PHP or in the generated files, or a tool is missing. Do what `remediations` says. For generated PHP, undo your last change, write it in another way, and report a defect of WordPressHx.
- `remediations` holds the fix. Do that first, before you try an idea of your own.
- `errors` lists every error, each with its own `source` and `fix`.
- `reference` is a command, or one section of a very long README. Open only that section.
- An error with the code `WPHX2002` is a compiler's own message: a type error, a wrong name, or HTML that markup does not accept.

Do not edit `.wphx/` or the `scripts` of `package.json`. After changing `wordpress-hx.json`, run `wphx lock`. A theme cannot use npm packages yet.

## Where things go

| Place | What belongs there |
| --- | --- |
| `src/{{PATH}}/Site.hx` | the one declaration of the theme |
| `src/{{PATH}}/markup/` | templates: functions that return HTML, with the record of what each one reads |
| `test/{{PATH}}/` | tests |
| `assets/` | the stylesheet and hand-written templates |

A theme holds the design only. Routes, settings, post types and blocks belong in a plugin (`wphx new plugin <name>`). Templates cannot call WordPress: they get what their record names. Every file starts with its package, such as `package {{PACKAGE}}.markup;`. `markup/import.hx` holds the imports of that package.

## API card

`wphx` compiles these examples in its own tests, together with the other files of a new theme, so copy their shape. For a name that is not on this card, search `.wphx/runtime/ide/api/wordpresshx/`: it is the source of the API, with a comment on each name. Do not guess.

### The declaration

```haxe
// src/{{PATH}}/Site.hx
package {{PACKAGE}};

import {{PACKAGE}}.markup.*;
import wordpresshx.WordPress;

final class Site {
	public static final definition = WordPress.theme({
		description: "A quiet theme for reading.",
		stylesheet: "assets/theme.css",
		supports: [CustomLogo, PostThumbnails, ResponsiveEmbeds],
		menus: [
			MenuLocations.of("primary", "Primary menu"),
			MenuLocations.of("footer-menu", "Footer menu", {fallback: PageList})
		],
		header: SiteHeader.render,
		footer: SiteFooter.render,
		templates: [
			Templates.of(Index, Listing.render),
			Templates.of(Page, PageView.render),
			Templates.of(Archive, ArchiveView.render),
			Templates.of(NotFound, MissingView.render),
			Templates.external(Single, "assets/templates/single.php")
		]
	});
}
```

Each function that `Site.hx` names is a `public static function` of a `final class` with the name of its file.

Other fields: `name`, `version`, `author`, `license`, `namespace`, `updateUri`. The slots are `Index` (required), `Single`, `Page`, `Archive`, `FrontPage`, `Search` and `NotFound`. A request whose slot is empty ends at `Index`.

### Templates and their records

A template is a public static function that returns `ServerMarkup`. Its record is a `typedef` whose field names say what WordPress reads. A field that is not in this table is a compile error.

| Record | Fields |
| --- | --- |
| a post | `id:Int`, `title:String`, `link:ValidatedUrl`, `date:String`, `content:PostContent`, `postClass:String`, `thumbnail:TemplateTagHtml` (needs `PostThumbnails`) |
| a post of `Single` or `Page`, also | `pageLinks:TemplateTagHtml`, `comments:TemplateTagHtml` |
| the request, second parameter of a list | `pagination:TemplateTagHtml`, `archiveTitle:TemplateTagHtml` (`Archive`), `searchQuery:String` (`Search`) |
| the site: header, footer, `NotFound` | `name:String`, `description:String`, `homeUrl:ValidatedUrl`, `customLogo:TemplateTagHtml`, and each menu as `TemplateTagHtml`: `footer-menu` is `footerMenu` |

`Index`, `Archive`, `FrontPage` and `Search` take an `Array` of posts. `Single` and `Page` take one post. `NotFound` takes the site.

```haxe
// src/{{PATH}}/markup/ArchiveView.hx
package {{PACKAGE}}.markup;

typedef ArchivePost = {
	final title:String;
	final link:ValidatedUrl;
	final date:String;
	final thumbnail:TemplateTagHtml;
}

typedef ArchiveRequest = {
	final archiveTitle:TemplateTagHtml;
	final pagination:TemplateTagHtml;
}

final class ArchiveView {
	public static function render(posts:Array<ArchivePost>, request:ArchiveRequest):ServerMarkup {
		return <section class="archive">
			<h1>{request.archiveTitle}</h1>
			<p>{trn(posts.length, '${posts.length} post', '${posts.length} posts')}</p>
			<for {post in posts}>
				<article>
					{post.thumbnail}
					<h2><a href={post.link}>{post.title}</a></h2>
					<if {post.date != ""}><p>{post.date}</p></if>
				</article>
			</for>
			{request.pagination}
		</section>;
	}
}
```

```haxe
// src/{{PATH}}/markup/MissingView.hx
package {{PACKAGE}}.markup;

typedef MissingSite = {
	final name:String;
	final homeUrl:ValidatedUrl;
}

final class MissingView {
	public static function render(site:MissingSite):ServerMarkup {
		return <section class="missing">
			<h1>{tr("Nothing here")}</h1>
			<p><a href={site.homeUrl}>{tr('Back to ${site.name}')}</a></p>
		</section>;
	}
}
```

The footer reads the second menu:

```haxe
// src/{{PATH}}/markup/SiteFooter.hx
package {{PACKAGE}}.markup;

typedef Colophon = {
	final name:String;
	final footerMenu:TemplateTagHtml;
}

final class SiteFooter {
	public static function render(site:Colophon):ServerMarkup {
		return <footer class="site-footer">{site.footerMenu}<p>{site.name}</p></footer>;
	}
}
```

### Server HXX

Server HXX is HTML in a function that returns `ServerMarkup`. The compiler picks the escaping for each place.

- Write `class`, not `className`.
- `{value}` takes a `String`, an `Int`, `ServerMarkup`, `PostContent` or `TemplateTagHtml`. A `String` is always text; it can never become HTML.
- `<if {test}>...<elseif {test}>...<else>...</if>` and `<for {item in items}>...</for>` are the control tags. The test is a `Bool`: write `text != ""`, not `text`.
- `href` and `src` take a literal such as `"https://example.com/"`, or a `ValidatedUrl`.
- Not accepted: `style`, `onclick`, `<script>`, `<textarea>`, `<select>`. CSS goes into `assets/theme.css`.
- An `<img>` needs an `alt`. Do not write a skip link or `<main>`: the generated files have them.
- `Markup.empty()` is no output.
- `tr("...")` and `trn(count, "one", "many")` translate. The text must be a literal; `'...${name}...'` is one.

### Hand-written templates

`Templates.external` copies a PHP file into the theme. WordPressHx checks only its PHP syntax: escaping is yours.

```php
<?php // assets/templates/single.php
defined( 'ABSPATH' ) || exit;
get_header();
?>
<main id="content">
	<?php
	while ( have_posts() ) {
		the_post();
		the_title( '<h1>', '</h1>' );
		the_content();
	}
	?>
</main>
<?php
get_footer();
```

### Tests

A test is a public static function without parameters, in a class whose name ends with `Test`. It fails when it throws. There is no assertion library.

```haxe
// test/{{PATH}}/ReadingTimeTest.hx
package {{PACKAGE}};

final class ReadingTimeTest {
	public static function shortTextTakesOneMinute():Void {
		final minutes = ReadingTime.minutes(40);
		if (minutes != 1) {
			throw new haxe.Exception('expected 1, got $minutes');
		}
	}
}
```

## Haxe for PHP and TypeScript developers

```haxe
// src/{{PATH}}/ReadingTime.hx
package {{PACKAGE}};

/** A closed set of texts, like a TypeScript union of strings. */
enum abstract Pace(String) {
	final Slow = "slow";
	final Fast = "fast";
}

final class ReadingTime {
	static inline final WORDS_PER_MINUTE = 200;

	public static function minutes(words:Int, pace:Pace = Fast):Int {
		final perMinute = switch pace {
			case Slow: Std.int(WORDS_PER_MINUTE / 2);
			case Fast: WORDS_PER_MINUTE;
		};
		return words < perMinute ? 1 : Std.int(words / perMinute);
	}

	public static function label(words:Null<Int>):String {
		if (words == null) {
			return "";
		}
		return '${minutes(words)} min';
	}
}
```

- **Null.** Only `Null<T>` and `?field` can be null, and the compiler refuses to use one untested. Test with `if (x == null) return ...;`, or write `x ?? other`.
- **Text.** Only single quotes interpolate: `'$name'`, `'${a.b}'`. `"$name"` prints the dollar sign, without an error.
- **Enum abstract.** Its constants need no prefix where the type is known. It does not mix with `String`.
- **Records.** A `typedef` with `final` fields is a record. In markup every field must be there: no `?`.
- **Everything is an expression.** `switch` and `if` return values. `switch` has no `break`, and must name every case of an enum.
- **No untyped code.** Do not write `Dynamic`, `Any`, `cast`, `untyped` or `Reflect`. They turn the checks off. Declare a `typedef` instead.
- **Names.** Types start with a capital, packages are lowercase, and a type is found without an import only when its file has its name.
- **Numbers.** `Int` has 32 bits, and `/` gives a `Float`: use `Std.int(a / b)`.
- The markup package compiles to PHP by another compiler, which takes less of Haxe: no `Float` values, no `for (i => x in list)`. Its errors say so.

## What the compiler does not check

- What a file of `Templates.external` prints: its escaping, its links, the values it reads.
- CSS, colors, contrast and layout.
- How the theme looks and works in WordPress. Only a site shows that.

**Name each escape hatch in your report or pull request**, with the reason: every `Templates.external`, `extern` and `@:nullSafety(Off)`. A reviewer reads these first.

## What WordPressHx cannot do yet

If a task needs one of these, stop and say so. Do not invent an API, and do not write PHP into `build/`.

- Block themes and `theme.json`; template parts, patterns and block styles.
- Child themes, page templates, and slots for one category or one post type.
- Widgets and sidebars, Customizer settings, and theme options.
- Hooks, REST routes, settings, post types or JavaScript in the theme: write a plugin.
- Your own queries in a template: the lists hold the posts of the request.
- Activating the theme in `wphx dev`.
