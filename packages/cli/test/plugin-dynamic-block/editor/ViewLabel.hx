package typed.cards.editor;

import js.Browser;
import wordpress.hx.gutenberg.i18n.I18n.__;

/** Both views use this label. Only the shared script has a German translation catalog. */
final class ViewLabel {
	public static function mark():Void {
		Browser.document.documentElement.setAttribute("data-view-label", __("Reading notes", "typed-cards"));
	}
}
