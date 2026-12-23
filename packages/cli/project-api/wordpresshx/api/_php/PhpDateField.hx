package wordpresshx.api._php;

#if php
import php.NativeAssocArray;
import wordpresshx.api.PostDate;
import wordpresshx.api.PostRefusal;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpPostDates;
import wordpresshx.api._php.PhpPostField;
import wordpresshx.api._php.PhpTypedReads;

/*
	`date`, which only a user who may publish sets, as in WordPress's editors.

	WordPress publishes a `future` post whose date has come and schedules a
	`publish` one whose date has not, each without a word. So the status and
	the date must agree.
 */
@:access(wordpresshx.api._php.PhpTypedReads)
@:access(wordpresshx.api._php.PhpTypedWrites)
final class PhpDateField extends PhpPostField {
	final date:PostDate;

	/* Whether it is the date that the post has already, which is no change. */
	var kept = false;

	public function new(date:PostDate) {
		this.date = date;
	}

	override public function dates():Bool {
		return true;
	}

	override public function allowed(write:PostWrite):Bool {
		return isKept(write)
			|| (write.postId > 0 ? Native.current_user_can("publish_post", write.postId) : PhpTypedWrites.typeAllows(write.postType, "publish_posts"));
	}

	override public function wrong(write:PostWrite):Null<PostRefusal> {
		// Zeros in the column would be no date again when the post becomes a draft.
		kept = isKept(write) && PhpPosts.text(Native.get_post_field("post_date_gmt", write.postId, "raw")) == PhpPostDates.column(date);
		return if (!date.isSet()) InvalidDate; else if (write.status == Future && !date.isFuture()) DatePassed; else if (write.status == Publish
			&& date.isFuture()) DateAhead; else null;
	}

	override public function fill(post:NativeAssocArray<QueryArg>):NativeAssocArray<QueryArg> {
		// A post that was published before the site got another time zone keeps its own local date, as in the REST API.
		if (!kept) {
			final gmt = PhpPostDates.column(date);
			post["post_date"] = Native.textArg(PhpPosts.text(Native.get_date_from_gmt(gmt)));
			post["post_date_gmt"] = Native.textArg(gmt);
			// Else wp_update_post takes the date of a draft that has none yet away again.
			post["edit_date"] = Native.boolArg(true);
		}
		return post;
	}

	override public function held(post:PostRow):Bool {
		return PhpPosts.text(PhpPosts.field(post.fields, "post_date_gmt")) == PhpPostDates.column(date);
	}

	function isKept(write:PostWrite):Bool {
		final post = write.postId > 0 && date.isSet() ? PhpTypedReads.known(Native.get_post(write.postId), [write.postType]) : null;
		return post != null && PhpPosts.date(post.status, post.fields) == date;
	}
}
#end
