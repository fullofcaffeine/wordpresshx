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
		var source:Iterable<String> = props.attributes.tags;
		if (props.attributes.tags.length == 0) {
			source = new AlternateTags();
		}
		final labels = Lambda.map(source, tag -> tag.toUpperCase());
		return <p>{labels.join(", ")}</p>;
	}

	static function main():Void {
		StaticBlock.register(Main, {
			name: "wordpresshx/save-effect-map-reassigned",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: edit,
			save: save
		});
	}
}

private final class AlternateTags {
	public function new() {}

	public function iterator():Iterator<String> {
		return [Std.string(Math.random())].iterator();
	}
}
