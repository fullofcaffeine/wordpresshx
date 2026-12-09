package blockroots.markup;

import blockroots.Card;
import wordpress.hx.hxx.Markup;
import wordpress.hx.hxx.ServerMarkup;

/** An early `Markup.empty()` renders nothing; locals may come before the return of the root. */
final class EmptyOrRoot {
	public static function render(card:Card):ServerMarkup {
		if (card.title.length == 0) {
			return Markup.empty();
		}
		final heading = card.title + "!";
		return (<article class="card"><h2>{heading}</h2></article>);
	}
}
