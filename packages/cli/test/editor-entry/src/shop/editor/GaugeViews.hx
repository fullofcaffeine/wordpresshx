package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The gauge's views. */
final class GaugeViews {
	public static function edit(props:EditProps<Gauge>):BrowserNode {
		return <div {...BlockProps.edit({className: "gauge"})} />;
	}

	public static function save(props:SaveProps<Gauge>):BrowserNode {
		return <div {...BlockProps.save({className: "gauge"})} />;
	}
}
