package nested.cards;

import nested.cards.editor.*;
import nested.cards.markup.ShelfView;
import wordpresshx.WordPress;

/**
	Blocks that hold blocks, all static but the shelf:

	- the card list admits only the blocks whose `parent` names it
	  (`allowedBlocks: []`), so cards; it starts with two, and has an earlier
	  saved form (a `div` where it now writes a `ul`);
	- a card may be placed only in a card list or a card pair (`parent`), and
	  holds any blocks of its own;
	- a badge may be placed anywhere inside a card list (`ancestor`), such as
	  in a card;
	- the card pair always holds the two cards its template gives it
	  (`templateLock: All`);
	- the shelf holds only WordPress's paragraphs, and is a dynamic block:
	  the editor saves its paragraphs, and its render function prints them
	  (`BlockContent`) inside the shelf;
	- the note has no relation, so a card list refuses it.
**/
final class Site {
	public static final definition = WordPress.plugin({
		blocks: [
			Blocks.staticBlock(CardList, {
				title: "Card list",
				category: Design,
				description: "Cards side by side.",
				allowedBlocks: [],
				edit: CardListViews.edit,
				save: CardListViews.save,
				deprecations: [
					Blocks.deprecated(CardList, {
						version: "1.0.0",
						save: CardListViews.saveDiv,
						migrate: CardListViews.keep
					})
				]
			}),
			Blocks.staticBlock(Card, {
				title: "Card",
				category: Design,
				parent: [CardList, CardPair],
				providesContext: CardContext,
				edit: CardViews.edit,
				save: CardViews.save
			}),
			Blocks.staticBlock(Badge, {
				title: "Badge",
				category: Design,
				ancestor: [CardList],
				edit: BadgeViews.edit,
				save: BadgeViews.save
			}),
			Blocks.staticBlock(CardPair, {
				title: "Card pair",
				category: Design,
				allowedBlocks: [Card],
				edit: CardPairViews.edit,
				save: CardPairViews.save
			}),
			Blocks.dynamicBlock(Shelf, {
				title: "Shelf",
				category: Text,
				allowedBlocks: [Paragraph],
				context: CardContext,
				edit: ShelfViews.edit,
				render: ShelfView.render
			}),
			Blocks.staticBlock(Note, {
				title: "Card note",
				category: Text,
				edit: NoteViews.edit,
				save: NoteViews.save
			})
		]
	});
}
