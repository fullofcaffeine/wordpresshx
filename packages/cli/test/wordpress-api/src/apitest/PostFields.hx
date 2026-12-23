package apitest;

import apitest.PostWrites.created;
import apitest.PostWrites.later;
import apitest.PostWrites.may;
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
	public static function run():Void {
		dates();
		// Every field: the rights of all of them, before anything about a value, then one save, the image, the terms and the meta.
		may("create_tasks publish_tasks publish_done_tasks edit_others_tasks assign_topics assign_term:5 read_post:80 edit_post_meta:206:_api_test_due");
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

		updated("a date of a null text", Posts.update(task(54), {title: "Same date", date: PostDate.site(null)}));
		// The rights come before what the stored date of the post says.
		may("edit_post:54 publish_post:54");
		updated("a draft dated ahead", Posts.updateWithoutPermissionCheck(task(54), {status: Draft, date: PostDate.gmt("2999-01-05 09:00")}));
		updated("published with the stored date", Posts.update(task(54), {status: Publish}));
		updated("published with the stored date, for another author", Posts.update(task(54), {status: Publish, author: 8}));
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

	/** What is a date, as it is stored on the site's clock and in UTC. */
	static function dates():Void {
		may("");
		for (date in [
			PostDate.site("2027-01-05T09:00"),
			PostDate.site("2027-01-05 09:00:30"),
			PostDate.gmt("2027-01-05T09:00:30"),
			PostDate.gmt("2027-01-05T09:00:30.125Z"),
			PostDate.at(Date.fromTime(1799139630000.)),
			// Not in UTC, whatever it says.
			PostDate.site("2027-01-05T09:00:30Z"),
			PostDate.gmt("2027-01-05T09:00:30+02:00"),
			PostDate.gmt("2027-1-5 9:00"),
			PostDate.gmt("2027-02-29 09:00"),
			PostDate.gmt("2027-01-05 24:00"),
			PostDate.gmt("2027-01-05"),
			PostDate.gmt("0000-00-00 00:00:00"),
			PostDate.gmt("0999-01-05 09:00"),
			PostDate.gmt("tomorrow"),
			PostDate.gmt("2027-01-05 09:00\n"),
			PostDate.gmt("")
		]) {
			Sys.println("date " + stored(date));
		}
		final second = 1000.0;
		for (ahead in [-3600, 30, 90]) {
			Sys.println('$ahead seconds ahead is future: ' + PostDate.at(Date.fromTime(Date.now().getTime() + ahead * second)).isFuture());
		}
		Sys.println("no date is future: " + PostDate.gmt("9999").isFuture());
	}

	@:access(wordpresshx.api.PostDate)
	static function stored(date:PostDate):String {
		#if php
		return haxe.Json.stringify(date.text) + (date.inGmt ? " in UTC" : " on the site's clock") + ": "
			+ (switch wordpresshx.api._php.PhpPostDates.read(date) {
				case null: "none";
				case read: read.site + ", " + read.gmt + " in UTC";
			});
		#else
		return "";
		#end
	}
}
