import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import sdk061.fixture.LegacyCalloutAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

class Main {
	static function main():Void {
		var seen = 0;
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/migrate-effect-captured-write",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(LegacyCalloutAttributes, {
					version: "0.9.0",
					save: CalloutBlock.legacySave,
					migrate: (old:LegacyCalloutAttributes) -> {
						seen++;
						return CalloutAttributes.migrated("NOTE", old.text);
					}
				})
			]
		});
	}
}
