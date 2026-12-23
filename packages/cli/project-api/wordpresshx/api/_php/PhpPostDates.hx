package wordpresshx.api._php;

#if php
import wordpresshx.api.PostDate;
import wordpresshx.api._php.Native;

/** A date as `wp_insert_post` takes it: the same moment on the site's clock and in UTC, both `Y-m-d H:i:s`. */
typedef StoredDate = {
	final site:String;
	final gmt:String;
}

/** `PostDate` on PHP. */
final class PhpPostDates {
	static inline final FORMAT = "Y-m-d H:i:s";

	/** The first year that a DATETIME column of MySQL holds. */
	static inline final FIRST = "1000";

	/** How far ahead a date is that `wp_insert_post` schedules, in seconds. */
	static inline final AHEAD = 60;

	/** The date, or null for a text that is none. */
	public static function read(date:Null<PostDate>):Null<StoredDate> {
		if (date == null || date.text == null) {
			return null;
		}
		final form = "/^([0-9-]{10})[T ]([0-9:]{5,8})" + (date.inGmt ? "(?:\\.[0-9]+)?Z?" : "") + "$/D";
		var text = PhpPosts.text(Native.preg_replace(form, "$1 $2", date.text));
		if (text.length == 16) {
			text += ":00";
		}
		// PHP reads 31 February as 3 March, and many other texts as some date: only the same text again is a date.
		final seconds = Native.strtotime(text + " UTC");
		if (!Native.is_int(seconds) || Native.gmdate(FORMAT, Native.intval(seconds)) != text || text < FIRST) {
			return null;
		}
		final gmt = date.inGmt ? text : PhpPosts.text(Native.get_gmt_from_date(text));
		return {site: PhpPosts.text(Native.get_date_from_gmt(gmt)), gmt: gmt};
	}

	/** Whether WordPress schedules a post with this date, and does not publish it. */
	public static function ahead(date:StoredDate):Bool {
		final seconds = Native.strtotime(date.gmt + " UTC");
		return Native.is_int(seconds) && Native.intval(seconds) - Native.time() >= AHEAD;
	}

	public static function isFuture(date:PostDate):Bool {
		final stored = read(date);
		return stored != null && ahead(stored);
	}

	/** The moment in UTC. */
	public static function utc(moment:Date):String {
		return Native.gmdate(FORMAT, Std.int(moment.getTime() / 1000));
	}
}
#end
