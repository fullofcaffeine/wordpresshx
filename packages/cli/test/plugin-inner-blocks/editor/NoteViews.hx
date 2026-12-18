package nested.cards.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** A note holds no blocks. */
final class NoteViews {
	public static function edit(props:EditProps<Note>):BrowserNode {
		return <p {...BlockProps.edit({className: "note"})}>{props.attributes.text}</p>;
	}

	public static function save(props:SaveProps<Note>):BrowserNode {
		return <p {...BlockProps.save({className: "note"})}>{props.attributes.text}</p>;
	}
}
