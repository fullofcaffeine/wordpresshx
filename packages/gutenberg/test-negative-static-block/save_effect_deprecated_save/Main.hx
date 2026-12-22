import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import sdk061.fixture.LegacyCalloutAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static var legacySaves = 0;

	static function legacySave(props:SaveProps<LegacyCalloutAttributes>):BrowserNode {
		legacySaves++;
		return <div class="wphx-callout-legacy"><p class="wphx-callout__message">{props.attributes.text}</p></div>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-deprecated-save",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(LegacyCalloutAttributes, {
					version: "0.9.0",
					save: legacySave,
					migrate: CalloutBlock.migrate
				})
			]
		});
	}
}
