package wordpress.hx.gutenberg.block._internal;

import genes.ts.Unknown;

/**
	A block's attributes object as `ServerSideRender` sends it to the block
	renderer endpoint, which checks every value against the block's
	registered attribute schema.

	WordPress's component takes the attributes of any block, so its
	property takes any object. Only `ServerPreview.of` makes a value,
	from the attributes of the edit props whose block name it sends with
	them, so the two always belong to one block.
**/
@:ts.type("Readonly<Record<string, unknown>>")
abstract PreviewAttributes(Unknown) {
	inline function new(value:Unknown) {
		this = value;
	}

	@:allow(wordpress.hx.gutenberg.block.ServerPreview)
	static inline function of<Attributes>(attributes:Attributes):PreviewAttributes {
		// ServerSideRender's `attributes` prop takes any block's attributes, and a
		// browser HXX prop contract needs one concrete type, so the edit props'
		// own attributes object is marked as Genes' boundary value here. It is
		// safe because the value is passed on as it is, never read in Haxe, and
		// always beside the name of the block whose edit props hold it.
		return new PreviewAttributes(Unknown.fromBoundary(attributes));
	}
}
