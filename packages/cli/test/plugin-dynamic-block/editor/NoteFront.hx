package typed.cards.editor;

import js.Browser;

/** Count the words across saved notes. Mark even an empty page so accidental execution is visible. */
final class NoteFront {
	public static function start():Void {
		final notes = Browser.document.getElementsByClassName("typed-note__message");
		var words = 0;
		for (index in 0...notes.length) {
			final note = notes.item(index);
			if (note != null) {
				final text = StringTools.trim(note.textContent ?? "");
				if (text != "") {
					words += ~/\s+/g.split(text).length;
				}
			}
		}
		Browser.document.documentElement.setAttribute("data-typed-notes-view", Std.string(words));
	}
}
