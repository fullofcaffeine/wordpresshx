import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

@:structInit final class OldTags {
	public var labels:Array<String> = [];
}

class Main {
	static function oldSave(props:SaveProps<OldTags>):BrowserNode {
		return <p {...BlockProps.save({className: "old-tags"})}>{props.attributes.labels.join(" ")}</p>;
	}

	static function migrate(old:OldTags):CalloutAttributes {
		final rows = [old].copy();
		rows[0].labels = ["new"];
		return CalloutAttributes.migrated("NOTE", rows[0].labels.join(", "));
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/migrate-effect-record-shallow",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(OldTags, {
					version: "0.9.0",
					save: oldSave,
					migrate: migrate
				})
			]
		});
	}
}
