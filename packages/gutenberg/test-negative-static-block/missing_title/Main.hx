import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

class Main {
	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/missing-title",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save
		});
	}
}
