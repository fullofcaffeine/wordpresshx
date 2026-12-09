package shop.editor;

import shop.Banner;
import shop.markup.BannerView;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** An edit view that calls server markup, which the editor compile sees as a stub. */
final class Leaky {
	public static function edit(props:EditProps<Banner>):BrowserNode {
		BannerView.render(props.attributes);
		return <p>{props.attributes.headline}</p>;
	}
}
