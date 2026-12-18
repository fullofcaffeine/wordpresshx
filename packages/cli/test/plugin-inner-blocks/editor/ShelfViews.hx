package nested.cards.editor;

import nested.cards.Shelf;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	A shelf of WordPress paragraphs, which starts with one. The shelf is a
	dynamic block: the editor saves only its paragraphs, and the server
	renders the shelf around them (`ShelfView.render`).
**/
final class ShelfViews {
	public static function edit(props:EditProps<Shelf>):BrowserNode {
		return <section {...BlockProps.edit({className: "shelf"})}>
			<h2>{props.attributes.heading}</h2>
			<div {...InnerBlocksProps.edit(props, {className: "shelf__items"}, {template: [Template.block(Paragraph)]})} />
		</section>;
	}
}
