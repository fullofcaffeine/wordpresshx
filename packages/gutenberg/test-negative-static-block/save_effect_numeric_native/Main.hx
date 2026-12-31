import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:structInit final class Main {
	public final label:String = "";

	@:native("notRegistered")
	public final minutes:Int = 5;

	static function edit(props:EditProps<Main>):BrowserNode {
		return <p>{props.attributes.label}</p>;
	}

	static function save(props:SaveProps<Main>):BrowserNode {
		return <p>{Math.isFinite(props.attributes.minutes) ? props.attributes.label : "unknown"}</p>;
	}

	static function main():Void {
		StaticBlock.register(Main, {
			name: "wordpresshx/save-effect-numeric-native",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
