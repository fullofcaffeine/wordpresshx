import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.StaticBlock;

class Main {
	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/string-category",
			title: "Negative fixture",
			category: "text",
			edit: CalloutBlock.edit,
			save: CalloutBlock.save
		});
	}
}
