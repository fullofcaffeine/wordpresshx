package quiet.press;

/** What `Reading` says of a list: its posts in words, and the minutes they take. */
typedef ReadingDigest = {
	final title:String;
	final minutes:Int;
}

/** How long a list takes to read. Ordinary Haxe outside the markup package, which the markup calls. */
final class Reading {
	/** The lines below a list, one paragraph each: how long it takes, and which posts have no title. */
	public static function lines(posts:Array<Summary>):Array<String> {
		final digest = digest(posts);
		final lines = [
			'${digest.title}, ${digest.minutes} minutes to read ' + [for (_ in 0...digest.minutes) "*"].join("")
		];
		final untitled = untitled(posts);
		if (untitled.length > 0) {
			lines.push("Without a title: " + untitled.join(", "));
		}
		return lines;
	}

	/** What the first line says of a list. */
	static function digest(posts:Array<Summary>):ReadingDigest {
		var counted:String;
		if (posts.length == 1) {
			counted = "One " + unit();
		} else {
			counted = posts.length + " " + unit() + "s";
		}
		return {title: counted, minutes: minutes(posts, true)};
	}

	/** The dates of the posts without a title. */
	static function untitled(posts:Array<Summary>):Array<String> {
		final dates:Array<String> = [];
		for (post in posts) {
			if (post.title == "") {
				dates.push(post.date);
			}
		}
		return dates;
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
