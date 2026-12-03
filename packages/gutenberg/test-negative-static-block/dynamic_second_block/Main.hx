import cards.Card;
import cards.CardAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.DynamicBlock;
import wordpress.hx.gutenberg.block.StaticBlock;

class Main {
	static function main():Void {
		StaticBlock.register(sdk061.fixture.CalloutAttributes, {
			name: "wordpresshx/first",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: sdk061.fixture.CalloutBlock.edit,
			save: sdk061.fixture.CalloutBlock.save
		});
		DynamicBlock.register(CardAttributes, {
			name: "wordpresshx/second",
			title: "Negative fixture",
			category: BlockCategory.Widgets,
			edit: Card.edit,
			render: cards.markup.CardView.render
		});
	}
}
