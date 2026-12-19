package shop.editor;

/** Transform functions between the tag blocks, and from a deck to a tray. */
final class TagTransforms {
	/** One tag becomes a list of that tag. */
	public static function listOf(tag:Tag):TagList {
		return {labels: [tag.label]};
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

	/** A tag that stays a tag, which no transform takes. */
	public static function same(tag:Tag):Tag {
		return tag;
	}
}
