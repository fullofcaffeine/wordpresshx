package shop.editor;

import shop.Banner;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.ServerPreview;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The dynamic banner can use the preview even alongside a static block. */
final class BannerEditor {
	public static function edit(props:EditProps<Banner>):BrowserNode {
		return <div {...BlockProps.edit({className: "banner-editor"})}>
			<p>{props.attributes.headline}</p>
			{ServerPreview.of(props)}
		</div>;
	}
}
