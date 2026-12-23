package wordpresshx.api;

/**
	The date of a post in a write, which says whose clock it is on:

	```haxe
	date: PostDate.site("2027-01-05T09:00")          // nine o'clock where the site is
	date: PostDate.gmt(post.dateGmt)                 // UTC, as `Posts` reads dates
	date: PostDate.at(DateTools.delta(Date.now(), DateTools.days(7)))
	```

	A bare `String` is a compile error, since `09:00` is another moment in
	each time zone. A text is `YYYY-MM-DDTHH:MM`, as a browser's
	`datetime-local` field sends it, also with seconds, or with a space in
	place of the `T`. A text in another form, or a day that no calendar has,
	is refused by the write, with `WrongDate`.
**/
final class PostDate {
	@:allow(wordpresshx.api._php)
	final text:String;

	@:allow(wordpresshx.api._php)
	final inGmt:Bool;

	function new(text:String, inGmt:Bool) {
		this.text = text;
		this.inGmt = inGmt;
	}

	/**
		A date and time on the site's clock (Settings > General > Timezone). A
		time that the clocks skip in spring is the one an hour later.
	**/
	public static function site(text:String):PostDate {
		return new PostDate(text, false);
	}

	/** A date and time in UTC, which WordPress calls GMT. The text may end in `Z`, with parts of a second before it, as `toISOString` of JavaScript writes them. */
	public static function gmt(text:String):PostDate {
		return new PostDate(text, true);
	}

	/** This moment, to the second. */
	public static function at(moment:Date):PostDate {
		#if php
		return new PostDate(wordpresshx.api._php.PhpPostDates.utc(moment), true);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		Whether the post would be scheduled: the date is a minute or more
		ahead. A post with such a date is `Future`, and any other `Publish`:

		```haxe
		{status: date.isFuture() ? Future : Publish, date: date}
		```
	**/
	public function isFuture():Bool {
		#if php
		return wordpresshx.api._php.PhpPostDates.isFuture(this);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}
}
