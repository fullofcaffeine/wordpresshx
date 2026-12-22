package quiet.press;

/** How long a list takes to read. Ordinary Haxe outside the markup package, which the markup calls. */
final class Reading {
	public static function note(posts:Int):String {
		var note = posts + " " + unit() + "s";
		if (posts == 1) {
			note = "One " + unit();
		}
		note += ', ${minutes(posts, true)} minutes to read';
		return note;
	}

	/** Whether a list has a note: one of this kind that is not empty. */
	public static function hasNote(posts:Int, kind:String):Bool {
		return posts > 0 && kind == unit();
	}

	static function unit():String {
		return "post";
	}

	/** Some minutes for each post, and one to choose. */
	static function minutes(posts:Int, choosing:Bool, each:Int = 3):Int {
		var total = choosing ? 1 : 0;
		for (_ in 0...posts) {
			total += each;
		}
		return total;
	}
}
