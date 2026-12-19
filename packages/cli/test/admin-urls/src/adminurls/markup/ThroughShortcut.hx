package adminurls.markup;

import adminurls.Shortcuts;
import wordpress.hx.hxx.ServerMarkup;

/** Markup that takes its link from project code outside the markup package. */
final class ThroughShortcut {
	public static function link(label:String):ServerMarkup {
		return <a href={Shortcuts.settings()}>{label}</a>;
	}
}
