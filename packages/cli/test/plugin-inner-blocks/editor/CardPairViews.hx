package nested.cards.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Two cards, side by side, that an author can edit but not add to, move or remove. */
final class CardPairViews {
	public static function edit(props:EditProps<CardPair>):BrowserNode {
		return <section {...BlockProps.edit({className: "card-pair"})}>
			<h2>{props.attributes.heading}</h2>
			<ul {...InnerBlocksProps.edit(props, {className: "card-pair__cards"}, {
				template: [Template.block(Card, {title: "Left"}), Template.block(Card, {title: "Right"})],
				templateLock: All,
				orientation: Horizontal
			})} />
		</section>;
	}

	public static function save(props:SaveProps<CardPair>):BrowserNode {
		return <section {...BlockProps.save({className: "card-pair"})}>
			<h2>{props.attributes.heading}</h2>
			<ul {...InnerBlocksProps.save(props, {className: "card-pair__cards"})} />
		</section>;
	}
}
