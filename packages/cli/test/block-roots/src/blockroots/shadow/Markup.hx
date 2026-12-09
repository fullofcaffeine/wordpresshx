package blockroots.shadow;

import wordpress.hx.hxx.ServerMarkup;

/** A project class named like the SDK's `Markup`, whose `empty()` renders an element. */
final class Markup {
	public static function empty():ServerMarkup {
		return <h2>Not empty</h2>;
	}
}
