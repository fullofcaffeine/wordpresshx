package acme.site.markup;

import acme.site.Finisher;
import acme.site.Task;
import wordpresshx.api.PostOf;

/** A markup-package function that writes through project code outside the package. */
final class ViaFinisher {
	public static function finish(task:PostOf<Task>):Bool {
		return Finisher.finish(task);
	}
}
