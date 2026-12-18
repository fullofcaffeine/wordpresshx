package shop.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A template that gives the note blocks of its own. */
final class TemplateChildrenViews {
	public static function edit(props:EditProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.edit(props, BlockProps.edit({}), {
			template: [Template.block(Note, {}, [Template.block(Paragraph)])]
		})} />;
	}

	public static function save(props:SaveProps<Rack>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({}))} />;
	}
}
