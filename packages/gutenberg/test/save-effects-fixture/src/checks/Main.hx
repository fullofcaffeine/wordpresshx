package checks;

import sdk061.fixture.CalloutAttributes;
import sdk061.fixture.CalloutBlock;
import sdk061.fixture.LegacyCalloutAttributes;
import wordpress.hx.gutenberg.block.BlockCategory;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.block.StaticBlock;
import wordpress.hx.gutenberg.browser.BrowserNode;

/**
	Save views that the effect check must admit, each beside a case that it
	refuses: an override of an abstract method, a list type that names itself,
	a literal that fills a caller’s array, a local function called twice,
	a field write on a record created by a comprehension,
	an `@:arrayAccess` write on an array the call made, and a save view and
	a migration written in place that call a macro, which the builder expands once.
**/
final class Main {
	static final CHAIN:Link = {label: "first", next: {label: "second", next: null}};

	static function addWords(into:Array<String>, text:String):Void {
		for (word in text.split(" ")) {
			((target:Array<String>) -> target.push(word))(into);
		}
	}

	static function view(props:SaveProps<CalloutAttributes>, label:String):BrowserNode {
		final shape:Shape = new Square();
		final labels = [for (row in [props.attributes]) {text: row.label}];
		labels[0].text = label + labels[0].text.toUpperCase();
		final markedWords = () -> {
			final words = [];
			final mark = (target:Array<String>) -> target.push(labels[0].text);
			mark(words);
			addWords(words, props.attributes.message);
			mark(words);
			return words.join(",");
		};
		final first:Words = props.attributes.label.split(" ");
		first[0] = "label";
		final next = CHAIN.next;
		return <p className={shape.name() + " " + first[0] + " " + (next == null ? "" : next.label)}>{markedWords()}</p>;
	}

	public static function main():Void {
		StaticBlock.register(CalloutAttributes, {
			name: "wordpresshx/save-effect-checks",
			title: "Save effect checks",
			category: BlockCategory.Text,
			edit: CalloutBlock.edit,
			save: (props:SaveProps<CalloutAttributes>) -> view(props, Once.label()),
			deprecations: [
				StaticBlock.deprecated(LegacyCalloutAttributes, {
					version: "0.9.0",
					save: CalloutBlock.legacySave,
					migrate: (old:LegacyCalloutAttributes) -> CalloutAttributes.migrated(OnceMigration.label(), old.text)
				})
			]
		});
	}
}
