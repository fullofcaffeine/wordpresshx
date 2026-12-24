package acme.site.markup;

import acme.site.Labels;

/** Markup that fires a hook itself. */
final class FiresHook {
	public static function title(label:String):String {
		return Labels.badge.apply(label);
	}
}
