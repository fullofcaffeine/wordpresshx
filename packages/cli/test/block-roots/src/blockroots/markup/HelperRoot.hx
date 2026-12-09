package blockroots.markup;

import blockroots.Card;
import wordpress.hx.hxx.ServerMarkup;

/** Another function's markup: the rule cannot see its root, so the render function returns the element itself. */
final class HelperRoot {
	public static function render(card:Card):ServerMarkup {
		return heading(card.title);
	}

	static function heading(title:String):ServerMarkup {
		return <h2>{title}</h2>;
	}
}
