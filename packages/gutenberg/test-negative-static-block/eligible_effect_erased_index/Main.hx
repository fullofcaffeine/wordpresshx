import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import sdk061.fixture.LegacyCalloutAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.CommentAttributes;
import wordpress.hx.gutenberg.block.StaticBlock;

using haxe.EnumTools.EnumValueTools;

enum Tone {
	Quiet;
	Loud;
}

class Main {
	static function ordinal(value:EnumValue):Int {
		return value.getIndex();
	}

	static function eligible(comment:CommentAttributes<LegacyCalloutAttributes>):Bool {
		return ordinal(Tone.Quiet) == 0;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/eligible-effect-erased-index",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(LegacyCalloutAttributes, {
					version: "0.9.0",
					save: CalloutBlock.legacySave,
					migrate: CalloutBlock.migrate,
					isEligible: eligible
				})
			]
		});
	}
}
