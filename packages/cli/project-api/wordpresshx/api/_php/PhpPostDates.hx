package wordpresshx.api._php;

#if php
import wordpresshx.api.PostDate;
import wordpresshx.api._php.Native;

/* `PostDate` on PHP. (No doc comment here, which Haxe would copy into the PHP.) */
final class PhpPostDates {
	static inline final FORMAT = "Y-m-d H:i:s";

	/* The first year that a DATETIME column of MySQL holds. */
	static inline final FIRST = "1000";

	/* How far ahead a date is that `wp_insert_post` schedules, in seconds. */
	static inline final AHEAD = 60;

	/* The date that a text gives, in UTC or on the site's clock; a text that is none is kept for `InvalidDate`. */
	public static function read(given:String, inGmt:Bool):PostDate {
		final form = "/^([0-9-]{10})[T ]([0-9:]{5,8})" + (inGmt ? "(?:\\.[0-9]+)?Z?" : "") + "$/D";
		var text = PhpPosts.text(Native.preg_replace(form, "$1 $2", given));
		if (text.length == 16) {
			text += ":00";
		}
		// PHP reads 31 February as 3 March, and many other texts as some date: only the same text again is a date.
		final seconds = Native.strtotime(text + " UTC");
		final date = !Native.is_int(seconds)
			|| Native.gmdate(FORMAT, Native.intval(seconds)) != text
			|| text < FIRST ? "" : inGmt ? text : PhpPosts.text(Native.get_gmt_from_date(text));
		return stored(date, "?" + given);
	}

	/* The date of a DATETIME column in UTC, `Y-m-d H:i:s`; for a text of another length, such as the year 10000, `otherwise`. Inline, so that a plugin that only reads posts is without this class. */
	public static inline function stored(gmt:String, otherwise:String):PostDate {
		return new PostDate(gmt.length == 19 ? gmt.substr(0, 10) + "T" + gmt.substr(11) + "Z" : otherwise);
	}

	/* The date as `wp_insert_post` takes it in UTC, `Y-m-d H:i:s`. */
	public static function column(date:PostDate):String {
		return date.text().substr(0, 10) + " " + date.text().substr(11, 8);
	}

	public static function siteText(date:PostDate):String {
		if (!date.isSet()) {
			return date == null ? "" : date.text().substr(1);
		}
		final text = PhpPosts.text(Native.get_date_from_gmt(column(date), "Y-m-d\\TH:i:s"));
		return text.substr(16) == ":00" ? text.substr(0, 16) : text;
	}

	/* In this format, or in the one of the site's option. `wp_date` uses the site's time zone and language. */
	public static function format(date:PostDate, format:Null<String>, option:String):String {
		return date.isSet() ? PhpPosts.text(Native.wp_date(format ?? PhpPosts.text(Native.get_option(option, "")), seconds(date))) : "";
	}

	public static function moment(date:PostDate):Null<Date> {
		return date.isSet() ? Date.fromTime(seconds(date) * 1000.0) : null;
	}

	/* Whether WordPress schedules a post with this date, and does not publish it. */
	public static function isFuture(date:PostDate):Bool {
		if (date == null) {
			throw new haxe.Exception("PostDate.isFuture of a null date: say what a post without a date is.");
		}
		return date.isSet() && seconds(date) - Native.time() >= AHEAD;
	}

	/* This moment in UTC. */
	public static function at(moment:Date):PostDate {
		return stored(Native.gmdate(FORMAT, Std.int(moment.getTime() / 1000)), "?");
	}

	static function seconds(date:PostDate):Int {
		return Native.intval(Native.strtotime(date.text()));
	}
}
#end
