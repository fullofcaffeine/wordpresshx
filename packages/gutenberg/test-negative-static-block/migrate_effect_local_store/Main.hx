import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import sdk061.fixture.LegacyCalloutAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

class Main {
	static function migrate(old:LegacyCalloutAttributes):CalloutAttributes {
		static var previous:Array<String> = [];
		final labels = [];
		previous = labels;
		final append = (target:Array<String>) -> target.push(old.text);
		append(labels);
		return CalloutAttributes.migrated("NOTE", old.text);
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/migrate-effect-local-store",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(LegacyCalloutAttributes, {
					version: "0.9.0",
					save: CalloutBlock.legacySave,
					migrate: migrate
				})
			]
		});
	}
}
