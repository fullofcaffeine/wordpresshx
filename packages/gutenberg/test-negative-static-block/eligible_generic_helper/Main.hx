import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.CommentAttributes;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

class Main {
	static function toned<Old>(comment:CommentAttributes<Old>):Bool {
		return comment.tone != "";
	}

	static function eligible(comment:CommentAttributes<OldCallout>):Bool {
		return toned(comment);
	}

	static function legacySave(props:SaveProps<OldCallout>):BrowserNode {
		return <p {...BlockProps.save({})}><span class="wphx-callout__message">{props.attributes.text}</span></p>;
	}

	static function migrate(old:OldCallout):CalloutAttributes {
		return CalloutAttributes.migrated(old.tone, old.text);
	}

	static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/eligible-generic-helper",
			title: "Negative fixture",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: CalloutBlock.save,
			deprecations: [
				StaticBlock.deprecated(OldCallout, {
					version: "0.9.0",
					save: legacySave,
					migrate: migrate,
					isEligible: eligible
				})
			]
		});
	}
}
