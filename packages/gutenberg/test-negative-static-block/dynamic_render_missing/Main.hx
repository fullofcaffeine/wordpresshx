import cards.Card;
import cards.CardAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.DynamicBlock;

class Main {
	static function main():Void {
		DynamicBlock.register(CardAttributes, {
			name: "wordpresshx/render-missing",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: Card.edit,
			render: cards.markup.MissingView.render
		});
	}
}
