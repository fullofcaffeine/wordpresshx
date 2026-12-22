import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;
import wordpress.hx.gutenberg.i18n.I18n.__;

class Main {
	/** A translation in a function that the save view calls: the stored HTML would hold the editor's language. */
	static function heading():String {
		return __("Note", "wordpresshx-probe");
	}

	static function save(props:SaveProps<CalloutAttributes>):BrowserNode {
		return <p className={heading()}>{props.attributes.message}</p>;
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-translation-helper",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: save
		});
	}
}
