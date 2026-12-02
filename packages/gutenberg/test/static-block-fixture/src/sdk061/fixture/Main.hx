package sdk061.fixture;

import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.StaticBlock;

final class Main {
	public static function main():Void {
		// MetadataMain still owns this fixture's published block.json: it also
		// declares a stylesheet asset, which the registered form does not take yet.
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/callout",
			title: "Durable callout",
			category: BlockCategory.Design,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(LegacyCalloutAttributes, {
					version: "0.9.0",
					save: CalloutBlock.legacySave,
					migrate: CalloutBlock.migrate,
					isEligible: CalloutBlock.legacyIsEligible
				})
			]
		});
	}
}
