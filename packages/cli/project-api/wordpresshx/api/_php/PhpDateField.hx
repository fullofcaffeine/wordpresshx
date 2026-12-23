package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostRefusal;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpPostDates;
import wordpresshx.api._php.PhpPostField;
import wordpresshx.api._php.PhpTypedReads;

/**
	`date`, which only a user who may publish sets, as in WordPress's editors.

	WordPress publishes a `future` post whose date has come and schedules a
	`publish` one whose date has not, each without a word. So the status and
	the date must agree.
**/
@:access(wordpresshx.api._php.PhpTypedWrites)
final class PhpDateField extends PhpPostField {
	final date:Null<StoredDate>;

	public function new(date:PostDate) {
		this.date = PhpPostDates.read(date);
	}

	override public function dates():Bool {
		return true;
	}

	override public function allowed(write:PostWrite):Bool {
		return write.postId > 0 ? Native.current_user_can("publish_post", write.postId) : PhpTypedWrites.typeAllows(write.postType, "publish_posts");
	}

	override public function wrong(write:PostWrite):Null<PostRefusal> {
		return if (date == null) InvalidDate; else if (write.status == Future && !PhpPostDates.ahead(date)) DatePassed; else if (write.status == Publish
			&& PhpPostDates.ahead(date)) DateAhead; else null;
	}

	override public function fill(post:NativeAssocArray<QueryArg>):NativeAssocArray<QueryArg> {
		if (date != null) {
			post["post_date"] = Native.textArg(date.site);
			post["post_date_gmt"] = Native.textArg(date.gmt);
			// Else wp_update_post takes the date of a draft that has none yet away again.
			post["edit_date"] = Native.boolArg(true);
		}
		return post;
	}

	override public function held(post:PostRow):Bool {
		return date != null && PhpPosts.text(PhpPosts.field(post.fields, "post_date_gmt")) == date.gmt;
	}
}
#end
