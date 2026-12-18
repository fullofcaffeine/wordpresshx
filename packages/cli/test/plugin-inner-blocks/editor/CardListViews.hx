package nested.cards.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.InnerBlocksProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.Template;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	The card list's own element holds its cards. It starts with two, the
	second with a badge; the earlier saved form wrote a `div` instead of the
	`ul`.
**/
final class CardListViews {
	public static function edit(props:EditProps<CardList>):BrowserNode {
		return <ul {...InnerBlocksProps.edit(props, BlockProps.edit({className: "card-list card-list--" + props.attributes.tone}), {
			template: [Template.block(Card, {title: "First card"}), Template.block(Card, {title: "Second card"}, [Template.block(Badge)])],
			orientation: Horizontal
		})} />;
	}

	public static function save(props:SaveProps<CardList>):BrowserNode {
		return <ul {...InnerBlocksProps.save(props, BlockProps.save({className: "card-list card-list--" + props.attributes.tone}))} />;
	}

	/** Version 1.0.0's save view. */
	public static function saveDiv(props:SaveProps<CardList>):BrowserNode {
		return <div {...InnerBlocksProps.save(props, BlockProps.save({className: "card-list card-list--" + props.attributes.tone}))} />;
	}

	/** The attributes did not change; the cards stay as they are. */
	public static function keep(old:CardList):CardList {
		return old;
	}
}
