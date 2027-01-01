package nested.cards.editor;

import nested.cards.CardContext;
import nested.cards.Shelf;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	A shelf of WordPress paragraphs, which starts with one. The shelf is a
	dynamic block: the editor saves only its paragraphs, and the server
	renders the shelf around them (`ShelfView.render`). Its edit view
	shows the current card title without copying it into the shelf.
**/
final class ShelfViews {
	public static function edit(props:EditProps<Shelf>, context:CardContext):BrowserNode {
		return <section {...BlockProps.edit({className: "shelf"})}>
			<h2>{props.attributes.heading}</h2>
			<p className="shelf__card">{context.title == "" ? "No card" : context.title}</p>
			<div {...InnerBlocksProps.edit(props, {className: "shelf__items"}, {template: [Template.block(Paragraph)]})} />
		</section>;
	}
}
