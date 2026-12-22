package apitest;

import wordpresshx.api.PostOf;
import wordpresshx.api.PostUpdate;
import wordpresshx.api.Posts;

/**
	Calls `Posts.update` and `Posts.updateWithoutPermissionCheck` once per
	case, in a fixed order, and prints what each returns. The Driver calls it
	last; test-wordpress-api.py writes the expected lines and WordPress calls
	by hand.
**/
final class Writes {
	public static function run():Void {
		final every = Posts.update(task(50), {
			due: "  O'Brien \\ \"24\" ",
			done: false,
			estimate: -2147483648,
			pinned: true
		});
		show("every field", every);
		show("first row", Posts.update(task(54), {due: "Monday"}));
		show("the same", Posts.update(task(50), {due: "O'Brien \\ \"24\"", estimate: -2147483648}));
		final due:Null<String> = null;
		show("null", Posts.update(task(50), {due: due, done: null}));
		show("not the post", Posts.update(task(53), {done: true}));
		show("not one field", Posts.update(task(57), {done: false, estimate: 9}));
		show("without the check", Posts.updateWithoutPermissionCheck(task(57), {estimate: 9}));
		show("stopped", Posts.update(task(58), {due: "Tuesday", estimate: 3, done: true}));
		for (id in [51, 55, 0]) {
			show("post " + id, Posts.updateWithoutPermissionCheck(task(id), {due: "Monday"}));
		}
		// A draft that the user may not read, as in a cron job.
		show("post 52", Posts.updateWithoutPermissionCheck(task(52), {done: true}));
		show("stopped, answering true", Posts.update(task(54), {pinned: true}));
		show("stopped, answering 0", Posts.updateWithoutPermissionCheck(task(52), {estimate: 3}));
		show("database", Posts.update(task(58), {done: true}));
		show("two requests", Posts.updateWithoutPermissionCheck(task(52), {pinned: false}));
		final missing:Null<PostOf<Task>> = null;
		show("no post", Posts.updateWithoutPermissionCheck(missing, {due: "Monday"}));
		final linked:PostOf<Linked> = {
			id: 50,
			status: Publish,
			title: "",
			slug: "",
			link: "",
			dateGmt: "",
			meta: {url: ""}
		};
		switch Posts.updateWithoutPermissionCheck(linked, {url: "x"}) {
			case Updated(_):
				Sys.println("not registered: updated");
			case Refused:
				Sys.println("not registered: refused");
			case Failed:
				Sys.println("not registered: failed");
		}
	}

	/** A task with this id, as plugin code could hold it from before the post changed. */
	static function task(id:Int):PostOf<Task> {
		return {
			id: id,
			status: Publish,
			title: "",
			slug: "",
			link: "",
			dateGmt: "",
			meta: {}
		};
	}

	static function show(label:String, result:PostUpdate<Task>):Void {
		Sys.println(label + ": " + switch result {
			case Updated(post): [
					"updated",
					Std.string(post.id),
					post.status.toString(),
					post.meta.due,
					Std.string(post.meta.done),
					Std.string(post.meta.estimate),
					Std.string(post.meta.pinned)
				].join("|");
			case Refused: "refused";
			case Failed: "failed";
		});
	}
}
