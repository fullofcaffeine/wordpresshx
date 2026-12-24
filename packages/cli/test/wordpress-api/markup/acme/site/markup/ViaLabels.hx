package acme.site.markup;

/** A markup-package function that fires a hook through other project code. */
final class ViaLabels {
	public static function title(label:String):String {
		return acme.site.Labels.filtered(label);
	}
}
