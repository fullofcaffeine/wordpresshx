package quiet.press.markup;

import wordpress.hx.hxx.ServerMarkup;

/** The text of a comment, with its length as a tooltip. */
final class Remark {
	public static function render(text:String):ServerMarkup {
		return <span class="remark" title={Reading.words(text)}>{text}</span>;
	}
}
