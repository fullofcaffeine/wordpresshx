package shop.editor;

/** Transform functions between the tag blocks, and from a deck to a tray. */
final class TagTransforms {
	/** One tag becomes a list of that tag. */
	public static function listOf(tag:Tag):TagList {
		return {labels: [tag.label]};
	}

	/** One tag becomes a list of that tag twice, a second transform of one tag. */
	public static function doubled(tag:Tag):TagList {
		return {labels: [tag.label, tag.label]};
	}

	/** Several tags merge into one list, in their order. */
	public static function merge(tags:Array<Tag>):TagList {
		return {labels: [for (tag in tags) tag.label]};
	}

	/** A list becomes a tag of its first label. */
	public static function first(list:TagList):Tag {
		return {label: list.labels.length > 0 ? list.labels[0] : "tag"};
	}

	/** A deck becomes a tray named after its tone; the tray gets the deck's blocks. */
	public static function trayOf(deck:Deck):Tray {
		return {label: deck.tone};
	}

	/** A deck becomes a tag named after its tone, which holds no blocks. */
	public static function tagOf(deck:Deck):Tag {
		return {label: deck.tone};
	}

	/** A caption becomes a tag, which a transform may not do yet: the caption's text is rich text. */
	public static function captionTag(caption:Caption):Tag {
		return {label: caption.text};
	}

	/** Several tags merge into one list, last first. */
	public static function mergeReversed(tags:Array<Tag>):TagList {
		final labels = [for (tag in tags) tag.label];
		labels.reverse();
		return {labels: labels};
	}

	/** A tag might become a list, which WordPress cannot make a block of. */
	public static function maybeList(tag:Tag):Null<TagList> {
		return null;
	}

	/** A deck becomes a list of its tone, a function of the wrong source. */
	public static function listOfDeck(deck:Deck):TagList {
		return {labels: [deck.tone]};
	}

	/** Two tags become a list, a function of two arguments. */
	public static function pair(first:Tag, second:Tag):TagList {
		return {labels: [first.label, second.label]};
	}

	/** A gauge becomes a tag that names its accent. */
	public static function tagOfGauge(gauge:Gauge):Tag {
		return {
			label: switch gauge.accent {
				case Plain: "plain";
				case Alert: "alert";
			}
		};
	}

	/** Several tags merge into one gauge, with an accent for each tag. */
	public static function gaugesOf(tags:Array<Tag>):Gauge {
		return {accent: tags.length > 1 ? Alert : Plain, accents: [for (tag in tags) tag.label == "alert" ? Alert : Plain]};
	}

	/** A tray becomes a deck of its label's tone. */
	public static function deckOf(tray:Tray):Deck {
		return {tone: tray.label};
	}

	/** A tag becomes a banner, a dynamic block. */
	public static function bannerOf(tag:Tag):shop.Banner {
		return {headline: tag.label};
	}

	/** A banner becomes a tag of its headline. */
	public static function tagOfBanner(banner:shop.Banner):Tag {
		return {label: banner.headline};
	}

	/** A tag that stays a tag, which no transform takes. */
	public static function same(tag:Tag):Tag {
		return tag;
	}
}
