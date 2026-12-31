import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:structInit final class Main {
	public final tags:Array<String> = [];

	static function edit(props:EditProps<Main>):BrowserNode {
		return <p>{props.attributes.tags.join(", ")}</p>;
	}

	static function save(props:SaveProps<Main>):BrowserNode {
		final seen = new Map<String, Bool>();
		seen.set("tea", true);
		return <p>{seen.exists("tea") ? "yes" : "no"}</p>;
	}

	static function main():Void {
		StaticBlock.register(Main, {
			name: "wordpresshx/save-effect-membership-shadow",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}
