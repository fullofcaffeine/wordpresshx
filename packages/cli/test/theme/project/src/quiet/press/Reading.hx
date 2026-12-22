package quiet.press;

/** How long a list takes to read. Ordinary Haxe outside the markup package, which the markup calls. */
final class Reading {
	public static function note(posts:Int):String {
		var note = posts + " posts";
		if (posts == 1) {
			note = "One post";
		}
		note += ', ${minutes(posts)} minutes to read';
		return note;
	}

	/** Some minutes for each post, and one to choose. */
	static function minutes(posts:Int, each:Int = 3):Int {
		var total = 1;
		for (_ in 0...posts) {
			total += each;
		}
		return total;
	}
}
