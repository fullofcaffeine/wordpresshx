package apitest;

import acme.site.Site;
import wordpresshx.api.Post;
import wordpresshx.api.Posts;
import wordpresshx.api.SiteInfo;

/**
	Calls every wordpresshx.api function once per case, in a fixed order, and
	prints what each returns. test-wordpress-api.py compiles it with the stock
	Haxe PHP target and runs it against stand-ins for the WordPress functions
	(harness.php); the expected lines are written by hand in that script.
**/
final class Driver {
	static function main():Void {
		// `type: Post` names the PostType value although the Post typedef is imported.
		final typed:Array<Post> = Posts.query({type: Post, status: Publish, limit: 5});
		print("query typed", typed);
		print("query default", Posts.query());
		print("query page draft over limit", Posts.query({type: Page, status: Draft, limit: 500}));
		print("query zero limit", Posts.query({limit: 0}));
		print("query not an array", Posts.query({status: Future}));
		print("query private", Posts.query({status: Private, limit: 2}));
		for (id in [7, 8, 0, -1, 10, 11, 12, 13, 14, 15]) {
			final post = Posts.get(id);
			Sys.println("get " + id + ": " + (post == null ? "null" : describe(post)));
		}
		Sys.println("name: " + SiteInfo.name());
		Sys.println("description: " + SiteInfo.description());
		Sys.println("heading: " + Site.heading());
		Reads.run();
		Contents.run();
		Writes.run();
		PostWrites.run();
		PostFields.run();
	}

	static function print(label:String, posts:Array<Post>):Void {
		Sys.println(label + ": [" + [for (post in posts) describe(post)].join(", ") + "]");
	}

	static function describe(post:Post):String {
		return post.id
			+ "|"
			+ post.type.toString()
			+ "|"
			+ post.status.toString()
			+ "|"
			+ post.title
			+ "|"
			+ post.slug
			+ "|"
			+ post.link
			+ "|"
			+ post.dateGmt;
	}
}
