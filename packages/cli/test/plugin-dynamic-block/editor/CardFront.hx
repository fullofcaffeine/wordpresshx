package typed.cards.editor;

import js.Browser;

/**
	The card's view script function, which the plugin's view script runs
	once on a public page that shows a card: it marks each card and counts
	them. It uses only the browser's DOM, so the view script depends on no
	WordPress script.
**/
final class CardFront {
	public static function start():Void {
		final cards = Browser.document.getElementsByClassName("typed-card");
		for (index in 0...cards.length) {
			final card = cards.item(index);
			if (card != null) {
				card.setAttribute("data-view", "ready");
			}
		}
		Browser.document.documentElement.setAttribute("data-typed-cards-view", Std.string(cards.length));
	}
}
