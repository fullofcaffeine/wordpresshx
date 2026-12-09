package blockroots.markup;

import blockroots.Card;
import wordpress.hx.hxx.ServerMarkup;

/** A condition at the top: the wrapper belongs to an element that is always there. */
final class ConditionalRoot {
	public static function render(card:Card):ServerMarkup {
		return <if {card.title.length > 0}><h2>{card.title}</h2></if>;
	}
}
