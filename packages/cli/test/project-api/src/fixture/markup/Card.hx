package fixture.markup;

import fixture.settings.GreetingSettings;
import wordpress.hx.hxx.ServerMarkup;

/** Markup functions that take settings: a render function (attributes first) and a filter. */
final class Card {
	public static function render(title:String, count:Int, settings:GreetingSettings):ServerMarkup {
		return <p class="card" data-title={title}>{settings.greeting}<if {settings.shout}>!</if></p>;
	}

	/** A markup-package filter: the title from WordPress, then a settings class. */
	public static function title(title:String, settings:GreetingSettings):ServerMarkup {
		return <span class="card-title">{title} {settings.greeting}</span>;
	}
}
