package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;

/** A dynamic block's render function: the block's attributes, then the settings it shows, in any order. */
final class Card {
	public static function render(title:String, count:Int, hook_tracer_shout:Bool, hook_tracer_greeting:String):ServerMarkup {
		return <p class="card" data-title={title}>{hook_tracer_greeting}<if {hook_tracer_shout}>!</if></p>;
	}
}
