package apitest;

import wordpresshx.api.Post;
import wordpresshx.api.PostList;
import wordpresshx.api.PostOf;
import wordpresshx.api.Posts;
import wordpresshx.api.Term;
import wordpresshx.api.Terms;

/**
	Calls `Posts.find`, `Posts.list` and `Terms.forPost` once per case, in a
	fixed order, and prints what each returns. The Driver calls it after the
	other reads; test-wordpress-api.py compiles it with the planned content
	of `planned-content.txt` and writes the expected lines and WordPress
	calls by hand.
**/
final class Reads {
	public static function run():Void {
		for (id in [50, 51, 52, 53, 54, 55, 0]) {
			final found = Posts.find(Task, id);
			Sys.println("find " + id + ": " + (found == null ? "null" : describe(found)));
		}
		tasks("list default", Posts.listWithTotal(Task));
		tasks("list draft", Posts.listWithTotal(Task, {
			status: Draft,
			perPage: 500,
			page: 0,
			orderBy: Title,
			order: Asc,
			search: "soup",
			term: {taxonomy: Topic, slug: "kitchen"},
			meta: {done: false}
		}));
		tasks("list past the end", Posts.listWithTotal(Task, {
			status: Private,
			perPage: 0,
			page: 3,
			orderBy: MenuOrder,
			meta: {estimate: 7}
		}));
		final slug:Null<String> = null;
		tasks("list pinned", Posts.listWithTotal(Task, {meta: {pinned: true}, term: {taxonomy: Topic, slug: slug}, search: null}));
		tasks("list due", Posts.listWithTotal(Task, {meta: {due: " Friday"}, page: 2}));
		tasks("list empty slug", Posts.listWithTotal(Task, {term: {taxonomy: Topic, slug: ""}, perPage: 3}));
		Sys.println("find note: " + (Posts.find(Note, 50) == null ? "null" : "a note"));
		// The same without the total: no count, also of a page past the end.
		Sys.println("list, no total: " + [
			for (task in Posts.list(Task, {meta: {due: " Friday"}, page: 2, perPage: 1}))
				describe(task)
		].join(", "));
		Sys.println("list pages, no total: " + Posts.list(Page, {page: 3}).length);
		final notes = Posts.listWithTotal(Note);
		Sys.println("list note: " + notes.posts.length + " " + notes.total + "/" + notes.pages);
		tasks("list label", Posts.listWithTotal(Task, {term: {taxonomy: Label, slug: "x"}}));
		tasks("list visitor pending", Posts.listWithTotal(Task, {status: Pending}));
		final core:PostList<Post> = Posts.listWithTotal(Post, {search: "", perPage: 2, term: {taxonomy: Topic, slug: "news"}});
		Sys.println("list post: [" + [for (post in core.posts) post.id + "|" + post.type.toString()].join(", ")
			+ "] "
			+ core.total
			+ "/"
			+ core.pages);
		final post = Posts.find(Post, 7);
		Sys.println("find post 7: " + (post == null ? "null" : post.title));
		final page = Posts.find(Page, 7);
		Sys.println("find page 7: " + (page == null ? "null" : page.title));
		terms("terms 50", Terms.forPost(Topic, Posts.find(Task, 50)));
		terms("terms 54", Terms.forPost(Topic, Posts.find(Task, 54)));
		terms("terms 53", Terms.forPost(Topic, Posts.find(Task, 53)));
		terms("terms 52", Terms.forPost(Topic, Posts.find(Task, 52)));
		terms("terms post 7", Terms.forPost(Topic, post));
	}

	public static function describe(task:PostOf<Task>):String {
		final meta = task.meta;
		return [
			Std.string(task.id),
			task.status.toString(),
			task.title,
			task.slug,
			task.link,
			task.date.gmtText(),
			meta.due,
			Std.string(meta.done),
			Std.string(meta.estimate),
			Std.string(meta.pinned)
		].join("|");
	}

	static function tasks(label:String, found:PostList<PostOf<Task>>):Void {
		Sys.println(label + ": [" + [for (post in found.posts) describe(post)].join(", ") + "] " + found.total + "/" + found.pages);
	}

	static function terms(label:String, found:Null<Array<Term>>):Void {
		Sys.println(label + ": " + (found == null ? "null" : "[" + [
			for (term in found)
				term.id + "|" + term.name + "|" + term.slug + "|" + term.parentId
		].join(", ") + "]"));
	}
}
