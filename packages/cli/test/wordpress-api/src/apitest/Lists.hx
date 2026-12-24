package apitest;

import wordpresshx.api.PostList;
import wordpresshx.api.PostStatus;
import wordpresshx.api.Posts;

/**
	Lists posts by their IDs, without some posts, without pages and of
	several statuses, once per case, in a fixed order. The Driver calls it
	after `Parts`; test-wordpress-api.py holds the lines and the WordPress
	calls, written by hand.
**/
final class Lists {
	static final OPEN = [Draft, PostStatus.Pending];

	public static function run():Void {
		// The order given, without the IDs that no post has. WordPress would read -301 as 301.
		show("ids", Posts.list(Task, {ids: [303, 0, 301, -301, 303]}));
		count("ids, with the total", Posts.listWithTotal(Task, {ids: [303, 301]}));
		// WordPress ignores post__not_in beside post__in.
		count("ids without some, a page", Posts.listWithTotal(Task, {
			ids: [303, 301, 302],
			exclude: [303],
			perPage: 1,
			page: 2
		}));
		show("without one", Posts.list(Task, {exclude: [301, 0]}));
		show("without none", Posts.list(Task, {exclude: []}));
		show("ids by title", Posts.list(Task, {ids: [302], orderBy: Title, order: Asc}));

		// WordPress reads an empty post__in or post_status as no filter. None of these runs a query.
		final hidden:Null<Array<Int>> = null;
		final statuses:Array<PostStatus> = [];
		show("no ids", Posts.list(Task, {ids: []}));
		show("no ids, all", Posts.listAll(Task, {ids: []}));
		show("no ids, unchecked", Posts.listWithoutPermissionCheck(Task, {ids: [], status: Draft}));
		show("only ids of nothing", Posts.list(Task, {ids: [0, -7]}));
		show("all of the ids left out", Posts.list(Task, {ids: [301], exclude: [301]}));
		show("null ids", Posts.list(Task, {ids: hidden}));
		count("no status", Posts.listWithTotal(Task, {status: statuses}));
		show("no status, unchecked", Posts.listAllWithoutPermissionCheck(Task, {status: statuses}));

		show("all", Posts.listAll(Task, {parent: 0, orderBy: MenuOrder, order: Asc}));
		show("all, unchecked", Posts.listAllWithoutPermissionCheck(Task, {status: [Draft, Publish]}));

		// A user who may read the drafts of others, a visitor, and users who may not read all that others wrote.
		Harness.wordpresshx_as(7, "edit_others_tasks read_post:307");
		show("two statuses", Posts.list(Task, {status: [Draft, Publish]}));
		Harness.wordpresshx_as(0, "");
		show("two statuses, a visitor", Posts.list(Task, {status: [Draft, Publish]}));
		show("no public status, a visitor", Posts.list(Task, {status: OPEN}));
		Harness.wordpresshx_as(7, "edit_others_tasks");
		count("three statuses, past the end", Posts.listWithTotal(Task, {status: [Publish, Draft, Private], page: 9}));
		Harness.wordpresshx_as(7, "read_post:307");
		show("all of two statuses", Posts.listAll(Task, {status: OPEN}));

		// Without the condition of its own query, a list of several statuses could count the posts of others.
		count("filters suppressed", Posts.listWithTotal(Task, {status: [Publish, Draft]}));
		count("filters suppressed, past the end", Posts.listWithTotal(Task, {status: [Publish, Draft], page: 9}));

		// A post of a status that the list did not ask for, although the user may read it.
		show("another status", Posts.list(Task, {status: Draft}));
		show("another status than several", Posts.list(Task, {status: OPEN}));
		show("a page of another status", Posts.list(Page, {status: Draft}));
	}

	static function show(label:String, found:Array<{final id:Int;}>):Void {
		Sys.println(label + ": " + [for (task in found) task.id].join(", "));
	}

	static function count<T:{final id:Int;}>(label:String, found:PostList<T>):Void {
		Sys.println(label + ": " + [for (task in found.posts) task.id].join(", ") + " " + found.total + "/" + found.pages);
	}
}

/** What harness.php has beside its stand-ins. */
@:phpGlobal
private extern class Harness {
	static function wordpresshx_as(user:Int, allowed:String):Void;
}
