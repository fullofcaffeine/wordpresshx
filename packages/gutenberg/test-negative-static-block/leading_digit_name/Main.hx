import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

class Main {
	static function main():Void {
		// WordPress's PHP registry accepts a leading digit, but Gutenberg's registerBlockType does not.
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/2callout",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save
		});
	}
}
