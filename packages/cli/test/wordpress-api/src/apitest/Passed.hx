package apitest;

#if php
import wordpresshx.api.HookPost;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpHookPosts;

/**
	Posts as a hook passes them, made by harness.php: their values, and what
	`as` and `hasType` say. test-wordpress-api.py holds the lines and the
	WordPress calls, written by hand.
**/
final class Passed {
	public static function run():Void {
		for (name in ["task", "draft", "trash", "new", "page", "odd"]) {
			show(name, PhpHookPosts.passed(Harness.wordpresshx_passed(name)));
		}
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
