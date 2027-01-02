package apitest;

import wordpresshx.api.PostDate;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostStatus;
import wordpresshx.api.Posts;
#if php
import wordpresshx.api._php.PhpRenderedContent;
#end

/**
	Finds posts by a slug and by a meta value, reads posts without a
	permission check, and reads the content of posts, once per case, in a
	fixed order. The Driver calls it after `Reads`; test-wordpress-api.py
	holds the lines and the WordPress calls, written by hand.
**/
final class Contents {
	public static function run():Void {
		found("by due", Posts.findWithoutPermissionCheck(Task, {meta: {due: " Friday "}}));
		found("by done", Posts.findWithoutPermissionCheck(Task, {meta: {done: false}}));
		final nothing:Null<Int> = null;
		found("by no estimate", Posts.findWithoutPermissionCheck(Task, {meta: {estimate: nothing}}));
		found("by an empty due", Posts.findWithoutPermissionCheck(Task, {meta: {due: "  "}}));
		found("by the default due", Posts.findWithoutPermissionCheck(Task, {meta: {due: " soon "}}));
		found("by an empty slug", Posts.find(Task, {slug: " "}));
		found("by slug", Posts.find(Task, {slug: "Hidden"}));
		found("by slug, unchecked", Posts.findWithoutPermissionCheck(Task, {slug: "Hidden"}));
		final page = Posts.find(Page, {slug: "about"});
		Sys.println("page by slug: " + (page == null ? "null" : page.title));
		Sys.println("note by slug: " + (Posts.findWithoutPermissionCheck(Note, {slug: "x"}) == null ? "null" : "a note"));
		for (id in [52, 55, 51, 0]) {
			found("unchecked " + id, Posts.findWithoutPermissionCheck(Task, id));
		}
		final drafts = Posts.listWithoutPermissionCheck(Task, {status: Draft, page: 2, perPage: 5});
		Sys.println("drafts: " + drafts.length);
		final posts = Posts.listWithoutPermissionCheck(Post, {status: Private});
		Sys.println("private posts: " + [for (post in posts) post.title + " " + post.link].join(", "));
		final noStatus:Null<PostStatus> = null;
		final published = Posts.listWithoutPermissionCheck(Post, {status: noStatus});
		Sys.println("posts of no status: " + [for (post in published) post.title].join(", "));

		for (id in [50, 53, 51, 55, 59, 0, -1, 57]) {
			Sys.println("edit " + id + ": " + edit(id));
		}
		final missing:Null<PostOf<Task>> = null;
		Sys.println("no post: " + Posts.editUrl(missing));
		Sys.println("core edit: " + Posts.editUrl(Posts.find(Post, 7)));
		for (_ in 0...2) {
			try {
				edit(54);
			} catch (error:haxe.Exception) {
				Sys.println("edit 54 threw: " + error.message);
			}
		}

		for (id in [50, 53, 51, 0]) {
			text("stored " + id, Posts.storedContent(task(id)));
		}
		text("stored 53, unchecked", Posts.storedContentWithoutPermissionCheck(task(53)));
		text("stored 55, unchecked", Posts.storedContentWithoutPermissionCheck(task(55)));
		for (id in [50, 52, 53, 57]) {
			Sys.println("rendered " + id + ": " + nested(id));
		}
		// A filter throws for 54, each time that it is asked for.
		for (_ in 0...2) {
			try {
				Sys.println("rendered 54: " + nested(54));
			} catch (error:haxe.Exception) {
				Sys.println("rendered 54 threw: " + error.message);
			}
		}
		#if php
		ownPages();
		#end
	}

	#if php
	/** Which texts markup may print as they are. The case "rendered 50" rendered the task 50, and the post 7 inside it. */
	static function ownPages():Void {
		final post = '<p>text \\ of "7"</p>';
		final task = 'text \\ of "50"[null|' + post + "|50]";
		for (text in [post, task, post + "<script>", ""]) {
			Sys.println("own page " + text + ": " + PhpRenderedContent.isOwnPage(text));
		}
	}
	#end

	/** Also what a block in the content of a post calls (harness.php). */
	@:keep public static function nested(id:Int):String {
		final content = id == 7 ? Posts.renderedContent(Posts.find(Post, 7)) : Posts.renderedContent(task(id));
		return content == null ? "null" : Std.string(content);
	}

	/** A filter on the edit URL asks for the same link again (harness.php). */
	@:keep public static function edit(id:Int):String {
		return Posts.editUrl(task(id));
	}

	static function task(id:Int):PostOf<Task> {
		return {
			id: id,
			status: Publish,
			title: "",
			slug: "",
			link: "",
			date: PostDate.none(),
			authorId: 0,
			parentId: 0,
			menuOrder: 0,
			modified: PostDate.none(),
			meta: {}
		};
	}

	static function found(label:String, task:Null<PostOf<Task>>):Void {
		Sys.println(label + ": " + (task == null ? "null" : task.id + "|" + task.status.toString() + "|" + task.slug));
	}

	static function text(label:String, content:Null<String>):Void {
		Sys.println(label + ": " + (content ?? "null"));
	}
}
