package blockroots.markup;

import blockroots.Card;
import wordpress.hx.hxx.ServerMarkup;

/** An early `ServerMarkup.empty()` renders nothing; locals may come before the return of the root. */
final class EmptyOrRoot {
	public static function render(card:Card):ServerMarkup {
		if (card.title.length == 0) {
			return ServerMarkup.empty();
		}
		final heading = card.title + "!";
		return (<article class="card"><h2>{heading}</h2></article>);
	}
}
