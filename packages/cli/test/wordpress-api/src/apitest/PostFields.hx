package apitest;

import apitest.PostWrites.created;
import apitest.PostWrites.later;
import apitest.PostWrites.may;
import apitest.PostWrites.dated;
import apitest.PostWrites.post;
import apitest.PostWrites.task;
import apitest.PostWrites.updated;
import wordpresshx.api.PostDate;
import wordpresshx.api.Posts;

/**
	The fields of a write that only some plugins use, and the way back from
	the trash, printed as `PostWrites` does. The stand-in's site is six hours
	behind UTC; the user is 7, 8 writes tasks, 9 does not. Post 60 is a task
	above 61, which is above 62; 63 is a task that the user may not read. 80 is
	an image, 81 a PDF, 82 an image that the user may not read.
**/
final class PostFields {
	static inline final NO_DATE = "0000-00-00 00:00:00";

	public static function run():Void {
		dates();
		// Every field: the rights of all of them, before anything about a value, then one save, the image, the terms and the meta.
		may("create_tasks publish_tasks publish_done_tasks edit_others_tasks assign_topics assign_term:5 read_post:80 edit_post_meta:209:_api_test_due");
		created("create with every field", Posts.create(Task, {
			title: "Soon",
			excerpt: "It's \\ short",
			status: later(),
			date: PostDate.site("2999-01-05T09:00"),
			author: 8,
			parent: 60,
			featuredImage: 80,
			terms: {
				taxonomy: Topic,
				slugs: ["kitchen"]
			},
			meta: {due: "Monday"}
		}));
		may("create_tasks edit_others_tasks");
		created("create with a date, without publish_tasks", Posts.create(Task, {title: "x", date: PostDate.gmt("2001-01-05 09:00")}));
		may("create_tasks publish_tasks");
		created("create for another author, without edit_others_tasks", Posts.create(Task, {title: "x", author: 8}));
		created("create for oneself", Posts.create(Task, {title: "Mine", author: 7}));
		may("create_tasks edit_others_tasks");
		created("create for a user who may not write tasks", Posts.create(Task, {title: "x", author: 9}));
		created("create for no user", Posts.createWithoutPermissionCheck(Task, {title: "x", author: 99}));
		created("create for user 0", Posts.createWithoutPermissionCheck(Task, {title: "x", author: 0}));
		created("create unchecked for a user who may not write tasks", Posts.createWithoutPermissionCheck(Task, {title: "Imported", author: 9}));
		may("create_tasks publish_tasks edit_tasks edit_others_tasks");
		created("create private with meta for another, without edit_private_tasks", Posts.create(Task, {status: Private, author: 8, meta: {due: "x"}}));

		// The status and the date must agree.
		created("scheduled in the past", Posts.createWithoutPermissionCheck(Task, {title: "x", status: Future, date: PostDate.gmt("2001-01-05 09:00")}));
		created("published in the future", Posts.createWithoutPermissionCheck(Task, {title: "x", status: Publish, date: PostDate.gmt("2999-01-05 09:00")}));
		created("no date", Posts.createWithoutPermissionCheck(Task, {title: "x", date: PostDate.site("2027-02-30 09:00")}));
		created("a draft with a date", Posts.createWithoutPermissionCheck(Task, {title: "Later", date: PostDate.site("2999-01-05 09:00")}));
		updated("a published task to the future", Posts.updateWithoutPermissionCheck(task(54), {date: PostDate.gmt("2999-01-05 09:00")}));
		may("edit_post:54");
		updated("a date, without publish_post", Posts.update(task(54), {date: PostDate.gmt("2001-01-05 09:00")}));
		may("edit_post:54 publish_post:54");
		updated("a date in the past", Posts.update(task(54), {date: PostDate.gmt("2001-01-05 09:00")}));

		// The parent: of the same type, not below the post, and one that the user may read.
		may("edit_post:60 edit_post:61");
		for (parent in [60, 61, 62, 7, 55, -1, 63]) {
			updated('60 below $parent', Posts.update(task(60), {title: "x", parent: parent}));
		}
		updated("61 to the top", Posts.update(task(61), {parent: 0}));
		Sys.println("a parent on a type without one: " + Posts.updateWithoutPermissionCheck(post(51), {parent: 0}).match(Refused(WrongParent)));

		// The image: a readable one with a picture. It is no save.
		may("edit_post:54 read_post:80 read_post:81");
		for (image in [80, 81, 82, 54, 0, -1]) {
			updated('the image $image', Posts.update(task(54), {featuredImage: image}));
		}
		// Null leaves a field as it is.
		updated("nothing given", Posts.update(task(54), {
			excerpt: null,
			date: null,
			author: null,
			parent: null,
			featuredImage: null
		}));

		updated("a date of a null text", Posts.update(task(54), {title: "Same date", date: null}));
		// A null that no type shows is no date, and never publishes a post.
		final hidden = PostDate.site(null);
		updated("a hidden null", Posts.updateWithoutPermissionCheck(task(54), {status: hidden.isFuture() ? Future : Publish, date: hidden}));
		// The rights come before what the stored date of the post says.
		may("edit_post:54 publish_post:54");
		updated("a draft dated ahead", Posts.updateWithoutPermissionCheck(task(54), {status: Draft, date: PostDate.gmt("2999-01-05 09:00")}));
		updated("published with the stored date", Posts.update(task(54), {status: Publish}));
		updated("published with the stored date, for another author", Posts.update(task(54), {status: Publish, author: 8}));
		// The date that the post has is no change, so it asks for no right; one that is not to come is refused with `Future`.
		may("edit_post:54");
		updated("its own date again", Posts.update(task(54), {title: "Kept", date: PostDate.gmt("2999-01-05 09:00")}));
		updated("no date for a post that has one", Posts.update(task(54), {title: "Kept too", date: PostDate.none()}));
		updated("scheduled for no date", Posts.updateWithoutPermissionCheck(task(54), {status: later(), date: PostDate.none()}));
		updated("scheduled", Posts.updateWithoutPermissionCheck(task(54), {status: Future, date: PostDate.gmt("2999-01-05 09:00")}));
		updated("scheduled again", Posts.updateWithoutPermissionCheck(task(54), {title: "Again", status: later()}));
		// No cron job ran.
		dated(54, "future", "2001-01-05 03:00:00", "2001-01-05 09:00:00");
		updated("scheduled again, when its time has passed", Posts.updateWithoutPermissionCheck(task(54), {title: "Late", status: later()}));
		updated("scheduled again, when its time has passed, not allowed", Posts.update(task(54), {title: "Late", status: later(), author: 8}));
		// wp_publish_post leaves a date that is to come; a save would schedule the post again.
		dated(54, "publish", "2999-01-05 03:00:00", "2999-01-05 09:00:00");
		updated("published again, with a date to come", Posts.updateWithoutPermissionCheck(task(54), {title: "Out", status: Publish}));
		// Zeros in UTC, which other code can leave: the date on the site's clock counts, but not for a post that has none yet.
		dated(54, "future", "2999-01-05 03:00:00", NO_DATE);
		updated("scheduled again, without a date in UTC", Posts.updateWithoutPermissionCheck(task(54), {title: "Zeros", status: later()}));
		dated(54, "future", "2999-01-05 03:00:00", NO_DATE);
		updated("its own date again, without one in UTC", Posts.update(task(54), {title: "Same zeros", date: PostDate.gmt("2999-01-05 09:00")}));
		dated(54, "private", "2001-01-05 03:00:00", NO_DATE);
		updated("a draft again, with its date", Posts.updateWithoutPermissionCheck(task(54), {status: Draft, date: PostDate.gmt("2001-01-05 09:00")}));
		dated(54, "pending", "2001-01-05 03:00:00", NO_DATE);
		final pending = Posts.findWithoutPermissionCheck(Task, 54);
		Sys.println("a pending post without a date: " + (pending != null && !pending.date.isSet()));
		dated(54, "future", "2001-01-05 03:00:00", "2001-01-05 09:00:00");
		updated("a date of an empty text", Posts.updateWithoutPermissionCheck(task(54), {title: "x", date: PostDate.site("")}));

		may("");
		updated("restore", Posts.restore(Task, 55));
		updated("restore, no such post", Posts.restore(Task, 999));
		updated("restore, no such post, unchecked", Posts.restoreWithoutPermissionCheck(Task, 999));
		// Not the post of the page that WordPress shows.
		updated("restore, no ID, unchecked", Posts.restoreWithoutPermissionCheck(Task, 0));
		may("delete_post:55 delete_post:61");
		updated("restore, not in the trash", Posts.restore(Task, 61));
		updated("restore, allowed", Posts.restore(Task, 55));
	}

	/** What is a date: its texts, and what is shown of it. */
	static function dates():Void {
		may("");
		for (text in [
			"2027-01-05T09:00",
			"2027-01-05 09:00:30",
			"2027-01-05T09:00:30Z",
			"9999-12-31 23:00"
		]) {
			shown('"$text" on the clock of the site', PostDate.site(text));
		}
		for (text in [
			"2027-01-05T09:00:30",
			"2027-01-05T09:00:30.125Z",
			"2027-01-05T09:00:30+02:00",
			"2027-1-5 9:00",
			"2027-02-29 09:00",
			"2027-01-05 24:00",
			"2027-01-05",
			"0000-00-00 00:00:00",
			"0999-01-05 09:00",
			"tomorrow",
			"2027-01-05 09:00\n",
			""
		]) {
			shown(haxe.Json.stringify(text) + " in UTC", PostDate.gmt(text));
		}
		shown("a moment", PostDate.at(Date.fromTime(1799139630000.)));
		shown("a moment in the year 10000", PostDate.at(Date.fromTime(253402300800000.)));
		shown("no date", PostDate.none());
		shown("null", null);

		final second = 1000.0;
		for (ahead in [-3600, 30, 90]) {
			Sys.println('$ahead seconds ahead is future: ' + PostDate.at(Date.fromTime(Date.now().getTime() + ahead * second)).isFuture());
		}
		Sys.println("no date is future: " + PostDate.gmt("9999").isFuture());
		final nothing:Null<PostDate> = null;
		Sys.println("null is future: " + (try Std.string(nothing.isFuture()) catch (error:haxe.Exception) error.message));
		shown("a hidden null", PostDate.gmt(null));

		// A date is before, after or the same as another; no date is none of these, and comes last in a sort.
		final early = PostDate.gmt("2027-01-05T14:59:59");
		final late = PostDate.site("2027-01-05T09:00");
		for (pair in [
			{name: "early, late", left: early, right: late},
			{name: "late, early", left: late, right: early},
			{name: "the same", left: late, right: PostDate.gmt("2027-01-05T15:00:00Z")},
			{name: "early, none", left: early, right: PostDate.none()},
			{name: "none, early", left: PostDate.none(), right: early},
			{name: "none, none", left: PostDate.none(), right: PostDate.none()},
			{name: "a text that is none, early", left: PostDate.gmt("0"), right: early},
			{name: "null, early", left: null, right: early}
		]) {
			final left = pair.left;
			final right = pair.right;
			Sys.println(pair.name + ": < " + (left < right) + ", <= " + (left <= right) + ", > " + (left > right) + ", >= " + (left >= right) + ", == "
				+ (left == right) + ", compare " + left.compare(right));
		}
	}

	static function shown(name:String, date:Null<PostDate>):Void {
		final moment = date.moment();
		Sys.println('$name: ' + (date.isSet() ? "a date" : "none") + " | " + date.gmtText() + " | " + haxe.Json.stringify(date.siteText()) + " | "
			+ date.formatDate() + " | " + date.formatTime() + " | " + date.formatDate("D j F, H:i:s") + " | "
			+ (moment == null ? "null" : Std.string(moment.getTime())));
	}
}
