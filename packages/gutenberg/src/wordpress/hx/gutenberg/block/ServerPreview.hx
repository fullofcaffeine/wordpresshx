package wordpress.hx.gutenberg.block;

import wordpress.hx.gutenberg.block._internal.PreviewAttributes;
import wordpress.hx.gutenberg.block._internal.ServerSideRender;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	A dynamic block's preview in the editor, rendered by the server.

	```haxe
	public static function edit(props:EditProps<Card>):BrowserNode {
		return <div {...BlockProps.edit({})}>
			{ServerPreview.of(props)}
		</div>;
	}
	```

	The preview is WordPress's own `ServerSideRender` component from
	`@wordpress/server-side-render`: it sends the block's name and current
	attributes to the block renderer REST endpoint
	(`/wp/v2/block-renderer/<name>`), which renders the block with
	`render_block()`, as the front end does, with the edited post as the
	current post, and shows the markup it returns. It asks again, after a
	short pause, whenever an attribute changes.

	The attributes of block supports (colors, spacing, the additional CSS
	class) are not sent (`skipBlockSupportAttributes`), so the preview's
	root does not repeat what the editor's own block wrapper
	(`BlockProps.edit`) already shows.

	Limits:

	- markup that is empty, such as `Markup.empty()`, shows WordPress's
	  "Block rendered as empty." notice;
	- the plugin's view script does not run in the preview;
	- the inner content (`BlockContent`) is empty: the endpoint renders the
	  block without inner blocks;
	- the context is the edited post's: `postId` and `postType` of the post
	  or page being edited, also for a block inside a Query Loop, and none
	  (the context class's defaults) in the widgets editors or when the site
	  editor edits a template;
	- the endpoint renders dynamic blocks only. The editor compile reports
	  `WPX6147` if a static block's edit view uses `ServerPreview.of`;
	- the attributes travel in the request's URL (a GET request), so very
	  long attribute values can exceed a server's URL length limit.
**/
class ServerPreview {
	public static function of<Attributes>(props:EditProps<Attributes>):BrowserNode {
		return <ServerSideRender block={props.name} attributes={PreviewAttributes.of(props.attributes)} skipBlockSupportAttributes={true} />;
	}
}
