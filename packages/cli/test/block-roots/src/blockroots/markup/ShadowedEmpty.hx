package blockroots.markup;

import blockroots.Card;
import wordpress.hx.hxx.Markup;
import blockroots.shadow.Markup;
import wordpress.hx.hxx.ServerMarkup;

/** `Markup` here is the project's class, imported after the SDK's: its `empty()` is not the SDK's empty markup. */
final class ShadowedEmpty {
	public static function render(card:Card):ServerMarkup {
		return Markup.empty();
	}
}
