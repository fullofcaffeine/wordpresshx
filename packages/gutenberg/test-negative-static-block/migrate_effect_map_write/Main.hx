import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:structInit final class Legacy {
	public final tags:Array<String> = [];
}

class Main {
	static function legacySave(props:SaveProps<Legacy>):BrowserNode {
		return <p>{props.attributes.tags.join(", ")}</p>;
	}

	static function migrate(old:Legacy):CalloutAttributes {
		final labels = Lambda.map(old.tags, tag -> {
			old.tags[0] = tag;
			return tag;
		});
		return CalloutAttributes.migrated("NOTE", labels.join(", "));
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/migrate-effect-map-write",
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
