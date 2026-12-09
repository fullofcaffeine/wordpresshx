package typed.cards.markup;

import typed.cards.Card;
import wordpress.hx.hxx.Markup;
import wordpress.hx.hxx.ServerMarkup;

/**
	Server HXX for the typed-cards/card block. wphx compiles the markup
	package through reflaxe.php; WordPress calls this through the generated
	render_callback with the block's attributes as one Card. A card without a
	title renders nothing, not even its wrapper element.
**/
final class CardView {
	public static function render(card:Card):ServerMarkup {
		if ("" == card.title) {
			return Markup.empty();
		} else {
			return <section class="typed-card" data-title={card.title}>
				<h2>{card.title}</h2>
				<p>{card.count} items</p>
				<if {card.highlighted}><strong>Featured</strong></if>
			</section>;
		}
	}
}
