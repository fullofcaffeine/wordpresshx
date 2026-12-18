package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** The rack's views without inner blocks, and a migration that keeps its attributes. */
final class PlainRackViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		return <div {...BlockProps.edit({})}>{props.attributes.label}</div>;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...BlockProps.save({})}>{props.attributes.label}</div>;
	}

	public static function keep(old:Rack):Rack {
		return old;
	}
}
