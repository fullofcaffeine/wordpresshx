package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A rack that starts with a dynamic crate holding a book. */
final class CrateRackViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({className: "rack"}), {
			template: [Template.block(shop.Crate, {}, [Template.block(Book, {title: "Inside"})])]
		})} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "rack"}))} />;
	}
}
