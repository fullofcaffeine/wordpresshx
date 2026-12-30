import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import sdk061.fixture.LegacyCalloutAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

using haxe.EnumTools.EnumValueTools;

enum Tone {
	Quiet;
	Loud;
}

class Main {
	static function migrate(old:LegacyCalloutAttributes):CalloutAttributes {
		return CalloutAttributes.migrated((Math.random() > 0.5 ? Tone.Quiet : Tone.Loud).getIndex() == 0 ? "NOTE" : "TIP", old.text);
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/migrate-effect-enum-index",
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
