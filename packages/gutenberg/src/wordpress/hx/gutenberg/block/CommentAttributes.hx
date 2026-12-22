package wordpress.hx.gutenberg.block;

#if macro
import haxe.macro.Expr;
#end

/**
	The attributes of a block's comment, as WordPress passes them to a
	deprecation's `isEligible`, read through that deprecation's attribute
	class `Old`.

	WordPress calls `isEligible` with the JSON of the block comment as it is
	stored (`rawBlock.attrs` in `@wordpress/blocks` 15.13.0): unchecked, without
	defaults, and without the attributes that are read from the block's HTML
	(`@:wpSource`). It asks this only of a block that the current save view
	accepts; a block that it does not accept tries each deprecation anyway.
	The comment may be in the current form or in an older one.

	`comment.name` reads the attribute `name` of `Old`. Its type is the
	attribute's own type, and its value is the comment's value when that value
	has the attribute's type, and the attribute's default otherwise (also when
	the comment does not hold it), as WordPress's parser gives an attribute of
	the block comment. A read never throws. Reading an attribute that
	WordPress does not save in the comment (one that `Old` takes from the HTML,
	or a local one), or a name that `Old` does not declare, is `WPX6124`.

	```haxe
	public static function isEligible(comment:CommentAttributes<OldNote>):Bool {
		return comment.pinned.toLowerCase() == "yes";
	}
	```
**/
@:ts.type("Readonly<Record<string, string | number | boolean | object | null>>")
abstract CommentAttributes<Old>(genes.ts.Unknown) {
	/** The value WordPress passed, which `CommentValues` checks before it reads it. */
	@:allow(wordpress.hx.gutenberg.block._internal.CommentValues)
	inline function _value():genes.ts.Unknown {
		return this;
	}

	/** `comment.name`: the attribute `name` of `Old`, as the comment holds it (`CommentAttributeReads`). */
	@:op(a.b) static macro function attribute<Old>(comment:ExprOf<CommentAttributes<Old>>, name:String):Expr {
		return wordpress.hx.gutenberg.block._internal.CommentAttributeReads.read(comment, name);
	}
}
