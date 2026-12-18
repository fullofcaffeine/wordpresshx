package wordpress.hx.gutenberg.block._internal;

/**
	The `ServerSideRender` props that `ServerPreview.of` sets: the block's
	name, its attributes as the edit props hold them, and
	`skipBlockSupportAttributes`, which leaves the attributes of block
	supports (colors, spacing, the additional CSS class) out of the request,
	so that the editor's own block wrapper shows them once.
**/
@:ts.type("{ readonly block: string; readonly attributes: Readonly<Record<string, unknown>>; readonly skipBlockSupportAttributes?: boolean }")
typedef ServerSideRenderProps = {
	final block:String;
	final attributes:PreviewAttributes;
	@:optional final skipBlockSupportAttributes:Bool;
}
