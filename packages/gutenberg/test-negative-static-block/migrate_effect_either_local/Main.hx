import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import sdk061.fixture.LegacyCalloutAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

private typedef Choice = haxe.extern.EitherType<Stamp, String>;

private final class Stamp {
	static var printed = 0;

	public function new() {}

	@:keep public function toString():String {
		return "stamp " + ++printed;
	}
}

class Main {
	static function migrate(old:LegacyCalloutAttributes):CalloutAttributes {
		final candidate:Choice = new Stamp();
		final text:String = candidate;
		return CalloutAttributes.migrated("NOTE", old.text + text);
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/migrate-effect-either-local",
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
