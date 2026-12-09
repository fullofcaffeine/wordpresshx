package fixture.editor;

import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Browser views shared by the static blocks of the tracer. */
final class NoteViews {
	public static function edit(props:EditProps<FAQItem>):BrowserNode {
		return <p>{props.attributes.question}</p>;
	}

	public static function save(props:SaveProps<FAQItem>):BrowserNode {
		return <p>{props.attributes.question}</p>;
	}
}
