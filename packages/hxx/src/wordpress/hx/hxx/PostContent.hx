package wordpress.hx.hxx;

/**
	A post's content as WordPress prints it in a theme: what `the_content()`
	prints for the current post of the Loop, after the `the_content` filters
	have rendered its blocks, shortcodes, embeds and paragraphs. A theme
	template reads it as a field of its record:

	```haxe
	typedef Entry = {
		final title:String;
		final content:PostContent;
	}

	public static function render(post:Entry):ServerMarkup {
		return <article><h1>{post.title}</h1><div class="entry-content">{post.content}</div></article>;
	}
	```

	Server HXX writes it as it is, without escaping, like `ServerMarkup`
	and `BlockContent`: it is HTML that WordPress already rendered, each
	block with its own escaping and the post content filtered for authors
	without `unfiltered_html`, exactly the HTML a hand-written theme prints
	with `the_content()`. It is its own type, not `ServerMarkup`, not
	`BlockContent` and not `String`: it has no constructor and no
	conversion from or to any of them, so a string that happens to contain
	markup cannot become `PostContent`, and server HXX refuses it in an
	attribute. At run time it is the PHP string that the theme's generated
	template reader buffered from `the_content()`.

	Only that reader produces one. A plugin loader cannot return it: the
	loader runs in the plugin's private runtime, where stock Haxe can turn
	any `String` into it with an unchecked conversion, so `WordPress.plugin`
	refuses it in a loader's result (`WPHX7501`).

	It declares no members: reflaxe.php reads an abstract over `String` as a
	plain string only while it declares none, as for `ServerMarkup`.

	As for `ServerMarkup`, that holds for programs reflaxe.php compiles: it
	rejects every member Haxe marks `:has_untyped`, refuses a value
	whose real type is not the one that its place asks for, also behind an
	unchecked conversion, and rejects a native extern call used as a value unless
	the extern is declared to return `String`. Untrusted compiler macros, and
	libraries that replace SDK modules on the class path, are outside this
	guarantee (ADR-012). A PHP caller is not bound by Haxe types: a markup
	function called from foreign PHP with its own content trusts that caller.
**/
abstract PostContent(String) {}
