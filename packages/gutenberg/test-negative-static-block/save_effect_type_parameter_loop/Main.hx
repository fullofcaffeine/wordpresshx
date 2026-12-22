import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function sum<T:Iterator<Int>>(ticks:T):Int {
		var total = 0;
		for (tick in ticks) {
			total += tick;
		}
		return total;
	}

	static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
		return <p>{props.attributes.message + sum(new Ticks(2))}</p>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-type-parameter-loop",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: save
		});
	}
}
