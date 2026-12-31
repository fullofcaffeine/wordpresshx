import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:structInit final class Main {
	public final label:String = "";

	public final minutes:Float = 0.0;

	static function edit(props:EditProps<Main>):BrowserNode {
		return <p>{props.attributes.label}</p>;
	}

	static function save(props:SaveProps<Main>):BrowserNode {
		return <p>{Std.isOfType(props.attributes.minutes, Int) ? props.attributes.label : "unknown"}</p>;
	}

	static function main():Void {
		StaticBlock.register(Main, {
			name: "wordpresshx/save-effect-int-shadow",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
