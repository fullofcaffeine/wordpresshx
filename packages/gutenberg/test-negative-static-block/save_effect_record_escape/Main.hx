import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:structInit final class Row {
	public var label:String = "";
}

class Main {
	static function edit(props:EditProps<Row>):BrowserNode {
		return <p>{props.attributes.label}</p>;
	}

	static function save(props:SaveProps<Row>):BrowserNode {
		final rows = [for (i in 0...2) {label: Std.string(i)}];
		rows[insert(rows, props.attributes)].label = "new";
		return <p>{props.attributes.label}</p>;
	}

	static function insert(rows:Array<{var label:String;}>, borrowed:Row):Int {
		rows[0] = borrowed;
		return 0;
	}

	static function main():Void {
		StaticBlock.register(Row, {
			name: "wordpresshx/save-effect-record-escape",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
