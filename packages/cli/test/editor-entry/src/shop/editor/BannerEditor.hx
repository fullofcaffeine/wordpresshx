package shop.editor;

import shop.Banner;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The banner's edit view. */
final class BannerEditor {
	public static function edit(props:EditProps<Banner>):BrowserNode {
		return <p {...BlockProps.edit({className: "banner-editor"})}>{props.attributes.headline}</p>;
	}
}
