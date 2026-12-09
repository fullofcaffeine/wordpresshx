package blockroots.markup;

import blockroots.Card;
import wordpress.hx.hxx.ServerMarkup;

/** One element at the top: it receives the block wrapper attributes. */
final class OneRoot {
	public static function render(card:Card):ServerMarkup {
		return <section class="card">
			<h2>{card.title}</h2>
		</section>;
	}
}
