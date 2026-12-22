package quiet.press;

/** How long a list takes to read. Ordinary Haxe outside the markup package, which the markup calls. */
final class Reading {
	public static function note(posts:Int):String {
		if (posts == 1) {
			return "One post, " + time(posts);
		} else {
			return Std.string(posts) + " posts, " + time(posts);
		}
	}

	static function time(posts:Int):String {
		return Std.string(minutes(posts)) + " minutes to read";
	}

	/** Three minutes for each post, and one to choose. */
	static function minutes(posts:Int):Int {
		return posts * 3 + 1;
	}
}
