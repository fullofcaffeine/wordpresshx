import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

final class Legacy {
	@:native("message")
	@:native("text")
	public final text:String = "";
}

class Main {
	static function legacySave(props:SaveProps<Legacy>):BrowserNode {
		return <p>{props.attributes.text}</p>;
	}

	static function migrate(old:Legacy):CalloutAttributes {
		return CalloutAttributes.migrated("NOTE", old.text);
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/renamed-legacy-attribute",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(Legacy, {
					version: "0.9.0",
					save: legacySave,
					migrate: migrate
				})
			]
		});
	}
}
