package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** WordPress's own template tuple where a `Template.block` entry belongs. */
final class TemplateEntryViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({}), {template: [["core/paragraph"]]})} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
