package recipes;

import haxe.ds.ReadOnlyArray;

/** The tags of a recipe, in the order a reader looks for them. */
final class TagList {
	/** Tags that come first, in this order; others follow alphabetically. */
	static final FIRST:ReadOnlyArray<String> = ["vegan", "quick"];

	final tags:Array<String>;

	public var count(get, never):Int;

	public function new(tags:Array<String>) {
		this.tags = [for (tag in tags) if (!StringTools.startsWith(tag, "_")) tag];
	}

	function get_count():Int {
		return tags.length;
	}

	public function ordered():Array<String> {
		final copy = tags.copy();
		copy.sort(compare);
		return copy;
	}

	static function compare(left:String, right:String):Int {
		final a = FIRST.indexOf(left);
		final b = FIRST.indexOf(right);
		if (a >= 0 || b >= 0) {
			return a < 0 ? 1 : b < 0 ? -1 : a - b;
		}
		return left < right ? -1 : left > right ? 1 : 0;
	}
}
