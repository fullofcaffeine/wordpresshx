package wordpresshx.api;

/**
	The date of a post: a moment, to the second, that `Posts` reads and
	writes. The same value goes back in a write, so `date: post.date` leaves
	the date as it is.

	```haxe
	post.date.formatDate()                           // for a visitor: "January 5, 2027"
	post.date.siteText()                             // for a form's `datetime-local` field
	date: PostDate.site(form.when)                   // and back: a text on the site's clock
	date: PostDate.gmt("2027-01-05T14:00:00Z")       // a text in UTC
	date: PostDate.at(DateTools.delta(Date.now(), DateTools.days(7)))
	post.date < PostDate.at(Date.now())              // has it come?
	```

	A bare `String` is a compile error in a write, since `09:00` is another
	moment in each time zone, and so is a `PostDate` in place of a text. A
	route answers it as `2027-01-05T14:00:00Z`, which JavaScript's `Date`
	reads.

	**A draft that nobody gave a date has none**: `isSet()` is false, each
	text of it is empty, a route answers `""`, and `date: post.date` leaves
	it without one. WordPress gives it a date when it is published.

	A text for `site` and `gmt` is `YYYY-MM-DDTHH:MM`, as a browser's
	`datetime-local` field sends it, also with seconds, or with a space in
	place of the `T`. A text in another form, such as one without a time or with
	an offset (`+02:00`), or a day that no calendar has, is refused by the
	write, with `InvalidDate`. An empty one is refused too, so
	that a form's cleared field cannot pass for a change that was made. For a
	text that can be null, say what null means, such as no change:
	`date: form.when == null ? null : PostDate.site(form.when)`.
**/
abstract PostDate(String) {
	// Markup takes a date from a loader and has no function of it: reflaxe.php takes an abstract over `String` that declares members for no string.
	#if !reflaxe
	/*
		`2027-01-05T14:00:00Z`, always in UTC, so that texts compare as moments do.
		`""` for no date, and `?` before a text that is none.
	 */
	@:allow(wordpresshx.api._php)
	inline function new(text:String) {
		this = text;
	}

	@:allow(wordpresshx.api._php)
	inline function text():String {
		return this;
	}

	/**
		A date and time on the site's clock (Settings > General > Timezone). A
		time that the clocks skip in spring is the one that much later, and one
		that they show twice in autumn is the first of the two.
	**/
	public static function site(text:String):PostDate {
		#if php
		// A null that the types did not show, such as one from an extern, is refused as an empty text is.
		return wordpresshx.api._php.PhpPostDates.read(text ?? "", false);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** A date and time in UTC, which WordPress calls GMT. The text may end in `Z`, with parts of a second before it, as `toISOString` of JavaScript writes them. */
	public static function gmt(text:String):PostDate {
		#if php
		return wordpresshx.api._php.PhpPostDates.read(text ?? "", true);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		This moment, to the second. WordPress sets the time zone of PHP to UTC,
		so `Date.fromString` reads a text as UTC, and not on the site's clock.
	**/
	public static function at(moment:Date):PostDate {
		#if php
		return wordpresshx.api._php.PhpPostDates.at(moment);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** No date, as a draft has that nobody gave one: for a post record that you write by hand. In a write it changes nothing. */
	public static inline function none():PostDate {
		return new PostDate("");
	}

	/** Whether it is a date: false for a draft without one, and for a text that is no date. */
	public function isSet():Bool {
		return this != null && this != "" && this.charAt(0) != "?";
	}

	/**
		The day in the site's date format (Settings > General) and language,
		on the site's clock, such as `January 5, 2027`, or in another format of PHP's
		`date`, such as `"j F, H:i"`. `""` when there is no date.
	**/
	public function formatDate(?format:String):String {
		#if php
		return wordpresshx.api._php.PhpPostDates.format(abstract, format, "date_format");
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** The time of day in the site's time format and language, on the site's clock, such as `9:00 am`. `""` when there is no date. */
	public function formatTime():String {
		#if php
		return wordpresshx.api._php.PhpPostDates.format(abstract, null, "time_format");
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		The date and time on the site's clock, as a `datetime-local` field
		takes it: `2027-01-05T09:00`, with the seconds unless they are 0.
		`PostDate.site` reads it back. `""` when there is no date, and the
		given text when it was none, so that a form can show what was sent.
	**/
	public function siteText():String {
		#if php
		return wordpresshx.api._php.PhpPostDates.siteText(abstract);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/**
		The date and time in UTC, as a route answers it: `2027-01-05T14:00:00Z`.
		`PostDate.gmt` reads it back, and `PostDate.site` refuses it. `""` when
		there is no date.
	**/
	public function gmtText():String {
		return isSet() ? this : "";
	}

	/** The moment, to count with, such as `DateTools.delta(moment, DateTools.days(7))`; null when there is no date. */
	public function moment():Null<Date> {
		#if php
		return wordpresshx.api._php.PhpPostDates.moment(abstract);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/** For a sort: negative when this date comes before the other one, 0 when both are the same, and positive after it. No date comes after every date. */
	public function compare(other:PostDate):Int {
		final here = isSet() ? this : "~";
		final there = other.isSet() ? other.text() : "~";
		return here == there ? 0 : here < there ? -1 : 1;
	}

	/** Whether the left date comes first. False, as for `>`, `<=` and `>=`, when one of the two is no date, which is neither before nor after. */
	@:op(A < B) static inline function isBefore(left:PostDate, right:PostDate):Bool {
		return ordered(left, right, false);
	}

	@:op(A > B) static inline function isAfter(left:PostDate, right:PostDate):Bool {
		return ordered(right, left, false);
	}

	@:op(A <= B) static inline function isNotAfter(left:PostDate, right:PostDate):Bool {
		return ordered(left, right, true);
	}

	@:op(A >= B) static inline function isNotBefore(left:PostDate, right:PostDate):Bool {
		return ordered(right, left, true);
	}

	/*
		In a text, such as `'On ${post.date}'`, it would be the UTC text. So the result is no `String`, which is a
		compile error. `trace` and others that take any value print it.
	 */
	@:op(A + B) static function joinedAfter(text:String, date:PostDate):PostDateInText {
		return new PostDateInText(text + date.gmtText());
	}

	@:op(A + B) static function joinedBefore(date:PostDate, text:String):PostDateInText {
		return new PostDateInText(date.gmtText() + text);
	}

	static function ordered(first:PostDate, second:PostDate, orEqual:Bool):Bool {
		return first.isSet() && second.isSet() && (first.text() < second.text() || (orEqual && first == second));
	}

	/**
		Whether a post with this date would be scheduled: the date is a minute or more
		ahead. A post with such a date is `Future`, and any other `Publish`:

		```haxe
		{status: date.isFuture() ? Future : Publish, date: date}
		```

		False for no date, so a copy of a draft without one would be published
		now. Where there can be none, write
		`date.isSet() ? (date.isFuture() ? Future : Publish) : Draft`, also for
		a date that can be null, which throws here.
	**/
	public function isFuture():Bool {
		#if php
		return wordpresshx.api._php.PhpPostDates.isFuture(abstract);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}
	#end
}

#if !reflaxe
/** What a `PostDate` in a text gives, which nothing takes: write `formatDate()`, `siteText()` or `gmtText()` of the date in the text. */
private abstract PostDateInText(String) {
	public function new(text:String) {
		this = text;
	}

	function text():String {
		return this;
	}

	@:op(A + B) static function before<T>(text:PostDateInText, other:T):PostDateInText {
		return new PostDateInText(text.text() + Std.string(other));
	}

	@:op(A + B) static function after(other:String, text:PostDateInText):PostDateInText {
		return new PostDateInText(other + text.text());
	}
}
#end
