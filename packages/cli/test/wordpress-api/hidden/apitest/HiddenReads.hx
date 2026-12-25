package apitest;

import wordpresshx.api.Posts;
import wordpresshx.api.Terms;

/**
	Reads published posts of `Task` as a post type with
	`hiddenFromVisitors`: test-wordpress-api.py compiles it with the define
	that wphx gives to such a plugin, and holds the lines and the WordPress
	calls, written by hand. Of the tasks, user 7 wrote 301 and the draft
	307, user 99 wrote 302, and 303, which a visitor sent, has no author.
**/
final class HiddenReads {
	static function main():Void {
		Harness.wordpresshx_as(0, "read_post:301 read_post:303");
		read("a visitor", 303);
		lists("a visitor");
		// The one way to show such a post to everybody.
		Harness.wordpresshx_found("303");
		show("a visitor, without the check", Posts.listWithoutPermissionCheck(Task, {status: Publish}));
		show("a visitor, one without the check", [Posts.findWithoutPermissionCheck(Task, 303)]);

		// WordPress lets every user who may read posts read a published one.
		Harness.wordpresshx_as(8, "read_post:301 read_post:303");
		read("another user", 301);
		read("another user", 303);

		Harness.wordpresshx_as(7, "read_post:301 read_post:303 read_post:307");
		read("its author", 301);
		read("its author", 302);
		lists("its author");

		Harness.wordpresshx_as(8, "read_post:301 read_post:303 read_post:307 edit_post:301 edit_post:303 edit_others_tasks");
		read("an editor", 303);
		lists("an editor");
		Harness.wordpresshx_may("");
	}

	static function read(who:String, id:Int):Void {
		show(who + " finds " + id, [Posts.find(Task, id)]);
		final terms = Terms.forPost(Topic, Posts.findWithoutPermissionCheck(Task, id));
		Sys.println(who + ", terms of " + id + ": " + (terms == null ? "null" : Std.string(terms.length)));
	}

	/** The stand-in answers each query with 301, as a query without its condition would. */
	static function lists(who:String):Void {
		Harness.wordpresshx_found("301");
		final counted = Posts.listWithTotal(Task);
		show(who + " lists " + counted.total, counted.posts);
		Harness.wordpresshx_found("301 307");
		show(who + " lists two statuses", Posts.list(Task, {status: [Publish, Draft]}));
	}

	static function show(label:String, found:Array<Null<{final id:Int;}>>):Void {
		Sys.println(label + ": " + [for (task in found) task == null ? "null" : Std.string(task.id)].join(", "));
	}
}

/** What harness.php has beside its stand-ins. */
@:phpGlobal
private extern class Harness {
	static function wordpresshx_as(user:Int, allowed:String):Void;
	static function wordpresshx_may(allowed:String):Void;
	static function wordpresshx_found(ids:String):Void;
}
