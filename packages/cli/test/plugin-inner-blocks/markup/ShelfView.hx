package nested.cards.markup;

import nested.cards.CardContext;
import nested.cards.Shelf;
import wordpress.hx.hxx.BlockContent;
import wordpress.hx.hxx.ServerMarkup;

/**
	The shelf on the page, rendered on the server: its heading, and the
	paragraphs that WordPress rendered from its inner blocks.
**/
final class ShelfView {
	public static function render(shelf:Shelf, context:CardContext, content:BlockContent):ServerMarkup {
		return <section class="shelf">
			<h2>{shelf.heading}</h2>
			<if {context.title != ""}><p class="shelf__card">{context.title}</p></if>
			<div class="shelf__items">{content}</div>
		</section>;
	}
}
