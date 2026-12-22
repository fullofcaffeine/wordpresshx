package quiet.press;

/** How long a list takes to read. Ordinary Haxe outside the markup package, which the markup calls. */
final class Reading {
	public static function note(posts:Array<Summary>):String {
		var counted:String;
		if (posts.length == 1) {
			counted = "One " + unit();
		} else {
			counted = posts.length + " " + unit() + "s";
		}
		final minutes = minutes(posts, true);
		return '$counted, $minutes minutes to read ' + [for (_ in 0...minutes) "*"].join("");
	}

	/** Whether a list has a note: one of this kind that is not empty. */
	public static function hasNote(posts:Int, kind:String):Bool {
		return posts > 0 && kind == unit();
	}

	static function unit():String {
		return "post";
	}

	/** Some minutes for each post, fewer for one without a title, and one to choose. */
	static function minutes(posts:Array<Summary>, choosing:Bool, each:Int = 3):Int {
		var total = choosing ? 1 : 0;
		for (post in posts) {
			total += post.title == "" ? 1 : each;
		}
		return total;
	}
}
