import cards.Card;
import cards.CardAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.DynamicBlock;

class Main {
	static function main():Void {
		DynamicBlock.register(CardAttributes, {
			name: "wordpresshx/with-save",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: Card.edit,
			save: Card.edit,
			render: cards.markup.CardView.render
		});
	}
}
