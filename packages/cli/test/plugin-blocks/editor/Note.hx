package typed.news.editor;

import wordpress.hx.gutenberg.block.BlockProps;
import wordpress.hx.gutenberg.block.EditAttributes;
import wordpress.hx.gutenberg.block.EditProps;
import wordpress.hx.gutenberg.block.PlainText;
import wordpress.hx.gutenberg.block.SaveProps;
import wordpress.hx.gutenberg.browser.BrowserNode;

/** Editor and saved views of the note block. */
final class Note {
	public static function edit(props:EditProps<NoteAttributes>):BrowserNode {
		return <aside {...BlockProps.edit({className: "typed-note"})}>
			<PlainText
				ariaLabel="Note message"
				className="typed-note__message"
				onChange={next -> EditAttributes.set(props, selected -> selected.message, next)}
				placeholder="Write a note"
				value={props.attributes.message}
			/>
		</aside>;
	}

	public static function save(props:SaveProps<NoteAttributes>):BrowserNode {
		return <aside {...BlockProps.save({className: "typed-note"})}>
			<p class="typed-note__message">{props.attributes.message}</p>
		</aside>;
	}
}
