package fixture.markup;

import fixture.settings.GreetingSettings;
import negative.blocks.Card;
import wordpress.hx.hxx.ServerMarkup;

/** Inline markup functions, for the negatives: generated PHP calls a callback by name. */
final class InlineViews {
	public static inline function title(title:String):ServerMarkup {
		return <b>{title}</b>;
	}

	public static inline function card(card:Card):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function plainCard(card:Card):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static inline function intro(settings:GreetingSettings):ServerMarkup {
		return <p>{settings.greeting}</p>;
	}
}
