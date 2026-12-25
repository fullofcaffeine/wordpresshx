package fixture.core;

import wordpresshx.api.HookPost;
import wordpresshx.api.Post;

/** Callbacks for generated core hook contracts. */
final class Pages {
	static var lastSaved = 0;
	static var queries = 0;

	public static function addFooter(content:String):String {
		return content + "<p>Last saved post: " + lastSaved + ", queries: " + queries + "</p>";
	}

	public static function rememberSave(postId:Int):Void {
		lastSaved = postId;
	}

	public static function shorterExcerpt(length:Int):Int {
		return Std.int(length / 11);
	}

	public static function closeComments(open:Bool, postId:Int):Bool {
		return open && postId != lastSaved;
	}

	/** pre_get_posts passes only the WP_Query object, so the callback takes nothing. */
	public static function countQuery():Void {
		queries++;
	}

	public static function markTitle(title:String, postId:Int):String {
		return title + " #" + postId;
	}

	/** transition_post_status passes the WP_Post after the two statuses. */
	public static function noteStatus(newStatus:String, oldStatus:String, post:HookPost):Void {
		final page = post.as(Page);
		if (page != null && newStatus != oldStatus) {
			lastSaved = page.id;
		}
	}
}
