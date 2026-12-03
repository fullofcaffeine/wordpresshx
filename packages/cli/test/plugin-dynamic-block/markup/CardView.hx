package typed.cards.markup;

import wordpress.hx.hxx.ServerMarkup;

/**
	Server HXX for the typed-cards/card block. wphx compiles the markup
	package through reflaxe.php; WordPress calls this through the generated
	render_callback with the block's attributes, in the order CardAttributes
	declares them.
**/
final class CardView {
	public static function render(title:String, count:Int, highlighted:Bool):ServerMarkup {
		return <section class="typed-card" data-title={title}>
			<h2>{title}</h2>
			<p>{count} items</p>
			<if {highlighted}><strong>Featured</strong></if>
		</section>;
	}
}
