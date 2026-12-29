package wordpress.hx.hxx;

/**
	The inner content of a block, as WordPress rendered it, which WordPress
	passes to a dynamic block's render callback as `$content` and core's own
	blocks print as it is: the markup of the block's inner blocks, and any
	HTML that the post stores between the block's comment delimiters. Wrap it
	in an element: it is not `ServerMarkup`, so `return content;` does not
	type.

	A dynamic block's render function receives it from the generated render
	adapter when it takes a `BlockContent` parameter, and must take it when
	the block's edit view shows inner blocks (`InnerBlocksProps.edit`):

	```haxe
	public static function render(card:Card, content:BlockContent):ServerMarkup {
		return <section class="card"><h2>{card.title}</h2>{content}</section>;
	}
	```

	Server HXX writes it as it is, without escaping, like `ServerMarkup`: it
	is HTML that WordPress already rendered from the post's blocks, each
	block with its own escaping and the post content filtered for authors
	without `unfiltered_html`. It is its own type, not `ServerMarkup` and not
	`String`: it has no constructor and no conversion from or to either, so
	a string that happens to contain markup cannot become `BlockContent`, a
	`BlockContent` cannot be returned as `ServerMarkup` without markup around
	it, and server HXX refuses it in an attribute. At run time it is the PHP
	string WordPress passed.

	Use `content.isEmpty()` to omit a wrapper when there is nothing to
	render. The inline query leaves the markup in its original type.

	As for `ServerMarkup`, that holds for programs reflaxe.php compiles: it
	rejects every member Haxe marks `:has_untyped`, refuses a value
	whose real type is not the one that its place asks for, also behind an
	unchecked conversion, and rejects a native extern call used as a value unless
	the extern is declared to return `String`. Untrusted compiler macros, and
	libraries that replace SDK modules on the class path, are outside this
	guarantee (ADR-012).

	As for `ServerMarkup`, a PHP caller is not bound by Haxe types: a render
	function called from foreign PHP with its own `$content` trusts that
	caller.
**/
abstract BlockContent(String) {
	/** True only for the empty string. Whitespace and the text `0` are content. **/
	public inline function isEmpty():Bool {
		return this == "";
	}
}
