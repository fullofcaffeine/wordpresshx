package apitest;

#if php
import wordpresshx.api.HookPost;
import wordpresshx.api.Posts;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpHookPosts;

/**
	Posts as a hook passes them, made by harness.php: their values, and what
	`as` and `hasType` say. test-wordpress-api.py holds the lines and the
	WordPress calls, written by hand.
**/
final class Passed {
	public static function run():Void {
		for (name in ["task", "draft", "trash", "new", "page", "odd", "edited", "sample", "removed"]) {
			show(name, PhpHookPosts.passed(Harness.wordpresshx_passed(name)));
		}
		for (id in [430, 431]) {
			link(id);
		}
		try {
			link(432);
		} catch (error:haxe.Exception) {
			Sys.println("link of 432 threw: " + error.message);
		}
		// The link that threw is not taken for one that is still being read.
		link(432);
	}

	static function link(id:Int):Void {
		final task = Posts.findWithoutPermissionCheck(Task, id);
		Sys.println("link of " + id + ": " + (task == null ? "null" : task.link));
	}

	static var thrown = false;

	/**
		A filter of `post_type_link` that reads the post whose link it filters,
		and for 431 another post whose filter does too. harness.php calls it.
	**/
	@:keep public static function address(url:String, post:WpPost):String {
		final passed = PhpHookPosts.passed(post);
		if (passed.id == 432 && !thrown) {
			thrown = true;
			throw new haxe.Exception("no address");
		}
		final task = passed.id == 430 ? passed.as(Task) : Posts.findWithoutPermissionCheck(Task, passed.id);
		final other = passed.id == 431 ? Posts.findWithoutPermissionCheck(Task, 433) : null;
		return url + "[" + (task == null ? "null" : task.slug + " " + task.link) + "]" + (other == null ? "" : "{" + other.link + "}");
	}

	static function show(name:String, post:HookPost):Void {
		final status = post.status;
		Sys.println("passed " + name + ": " + [
			Std.string(post.id),
			post.typeName,
			post.statusName,
			status == null ? "null" : status.toString(),
			post.title,
			post.slug,
			post.content,
			post.excerpt,
			post.date.gmtText(),
			post.modified.gmtText(),
			Std.string(post.authorId),
			Std.string(post.parentId),
			Std.string(post.menuOrder)
		].join("|"));
		final task = post.as(Task);
		if (task != null) {
			Sys.println("  a task: " + Reads.describe(task) + "|" + task.authorId + "|" + task.parentId + "|" + task.menuOrder + "|" + task.modified.gmtText());
		}
		final page = post.as(Page);
		if (page != null) {
			Sys.println("  a page: " + page.id + "|" + page.type.toString() + "|" + page.status.toString() + "|" + page.title + "|" + page.link);
		}
		Sys.println("  a blog post: "
			+ (post.as(Post) != null)
			+ ", types: "
			+ post.hasType(Task)
			+ " "
			+ post.hasType(Page)
			+ " "
			+ post.hasType(Post));
	}
}

@:phpGlobal
private extern class Harness {
	static function wordpresshx_passed(name:String):WpPost;
}
#end
