package fixture.markup;

import negative.blocks.Card;
import negative.settings.AdvancedSettings;
import wordpress.hx.hxx.ServerMarkup;

/** Render functions with the wrong shape, for the block negatives. */
final class NegativeViews {
	public static function card(card:Card):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function titled(title:String):ServerMarkup {
		return <p>{title}</p>;
	}

	public static function plain(card:Card):String {
		return card.title;
	}

	public static function unlisted(card:Card, settings:AdvancedSettings):ServerMarkup {
		return <p>{card.title}{settings.signature}</p>;
	}
}
