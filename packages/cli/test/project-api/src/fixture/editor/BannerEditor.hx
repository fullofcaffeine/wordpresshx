package fixture.editor;

import fixture.blocks.Banner;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Browser code: the server compiles cannot resolve its imports, so they see this module as a stub. */
final class BannerEditor {
	public static function edit(props:EditProps<Banner>):BrowserNode {
		return <div class="banner-editor">{props.attributes.headline}</div>;
	}
}
