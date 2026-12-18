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
**/
class ServerPreview {
	public static function of<Attributes>(props:EditProps<Attributes>):BrowserNode {
		return <ServerSideRender block={props.name} attributes={PreviewAttributes.of(props.attributes)} skipBlockSupportAttributes={true} />;
	}
}
