package stubfix;

import stubfix.editor.Both;
import stubfix.editor.Only;
import stubfix.editor.Views;
import stubfix.editor.parts.Panel;
import wordpresshx.WordPress;

/** Imports every stubbed module by name and uses none: this compiles. */
final class Imports {
	public static final definition = WordPress.plugin();
}
