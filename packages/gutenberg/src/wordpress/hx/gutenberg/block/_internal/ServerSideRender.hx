package wordpress.hx.gutenberg.block._internal;

/**
	Exact `ServerSideRender` export from `@wordpress/server-side-render`
	6.16.0: the block editor's preview of a block as the server renders it,
	through WordPress's block renderer REST endpoint
	(`/wp/v2/block-renderer/<name>`).

	Only `ServerPreview.of` uses it, so that the block name and the
	attributes always come from the same edit props.
**/
@:genes.jsxComponentProps("wordpress.hx.gutenberg.block._internal.ServerSideRenderProps")
@:jsRequire("@wordpress/server-side-render", "ServerSideRender")
extern class ServerSideRender {}
