package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;

/** Markup functions that take settings: a render function (attributes first) and a filter. */
final class Card {
	public static function render(title:String, count:Int, hook_tracer_shout:Bool, hook_tracer_greeting:String):ServerMarkup {
		return <p class="card" data-title={title}>{hook_tracer_greeting}<if {hook_tracer_shout}>!</if></p>;
	}

	/** A markup-package filter: the title from WordPress, then a setting. */
	public static function title(title:String, hook_tracer_greeting:String):ServerMarkup {
		return <span class="card-title">{title} {hook_tracer_greeting}</span>;
	}
}
