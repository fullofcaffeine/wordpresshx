package typed.cards.markup;

import typed.cards.Card;
import typed.cards.CardContext;
import wordpress.hx.hxx.BlockContent;
import wordpress.hx.hxx.Markup;
import wordpress.hx.hxx.ServerMarkup;

/**
	Server HXX for the typed-cards/card block. wphx compiles the markup
	package through reflaxe.php; WordPress calls this through the generated
	render_callback with the block's attributes as one Card, its context as
	one CardContext, and the markup WordPress rendered for its inner blocks.
	A card without a title renders nothing, not even its wrapper element.
**/
final class CardView {
	public static function render(card:Card, context:CardContext, content:BlockContent):ServerMarkup {
		if ("" == card.title) {
			return Markup.empty();
		} else {
			return <section class="typed-card" data-title={card.title} data-post-type={context.postType}>
				<h2>{card.title}</h2>
				<p>{card.count} items</p>
				<if {card.highlighted}><strong>Featured</strong></if>
				<p class="typed-card__context">Post {context.postId} in query {context.queryId}</p>
				{content}
			</section>;
		}
	}
}
