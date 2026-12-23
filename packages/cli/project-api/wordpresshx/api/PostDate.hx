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
	place of the `T`. A text in another form, such as one without a time or with
	an offset (`+02:00`), or a day that no calendar has, is refused by the
	write, with `InvalidDate`. A null text gives null, which leaves the
	date as it is, as for any other field. An empty one is refused too, so
	that a form's cleared field cannot pass for a change that was made.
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
	public static function site(text:Null<String>):Null<PostDate> {
		return text == null ? null : new PostDate(text, false);
	}

	/** A date and time in UTC, which WordPress calls GMT. The text may end in `Z`, with parts of a second before it, as `toISOString` of JavaScript writes them. */
	public static function gmt(text:Null<String>):Null<PostDate> {
		return text == null ? null : new PostDate(text, true);
	}

	/**
		This moment, to the second. WordPress sets the time zone of PHP to UTC,
		so `Date.fromString` reads a text as UTC, and not on the site's clock.
	**/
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

		When the text can be null, say what a post without a date is, such as
		`date == null ? Draft : date.isFuture() ? Future : Publish`.
	**/
	public function isFuture():Bool {
		#if php
		return wordpresshx.api._php.PhpPostDates.isFuture(this);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}
}
