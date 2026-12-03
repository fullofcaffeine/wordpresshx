package typed.cards.editor;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.DynamicBlock;

/**
	The plugin's editor entry: one dynamic block, declared once. `render` is
	the full path of the server function, which this entry does not import.
**/
final class Editor {
	public static function main():Void {
		DynamicBlock.register(CardAttributes, {
			name: "typed-cards/card",
			title: "Typed card",
			category: BlockCategory.Widgets,
			description: "A card rendered on the server by Haxe.",
			icon: "index-card",
			supports: {
				html: false
			},
			edit: Card.edit,
			render: typed.cards.markup.CardView.render
		});
	}
}
