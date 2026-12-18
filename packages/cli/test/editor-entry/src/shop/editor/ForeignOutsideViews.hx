package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.ForeignBlock;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** `ForeignBlock.named` in an edit view, where it names no block. */
final class ForeignOutsideViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		ForeignBlock.named("woocommerce/product-image");
		return <div {...BlockProps.edit({})} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...BlockProps.save({})} />;
	}
}
