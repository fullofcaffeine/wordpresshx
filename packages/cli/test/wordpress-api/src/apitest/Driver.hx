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
		print("posts typed", Posts.list(Post, {perPage: 5}));
		print("pages draft over the limit", Posts.list(Page, {status: Draft, perPage: 500}));
		print("posts private", Posts.list(Post, {status: Private, perPage: 0}));
		for (id in [7, 8, 0, -1, 10, 11, 12, 13, 14, 15]) {
			final post = Posts.find(Post, id);
			Sys.println("find post " + id + ": " + (post == null ? "null" : describe(post)));
		}
		Sys.println("name: " + SiteInfo.name());
		Sys.println("description: " + SiteInfo.description());
		Sys.println("heading: " + Site.heading());
		Reads.run();
		Contents.run();
		Writes.run();
		Parts.run();
		Fires.run();
		Lists.run();
		Choices.run();
		#if php
		Passed.run();
		#end
		PostWrites.run();
		PostFields.run();
	}

	static function print(label:String, found:Array<Post>):Void {
		Sys.println(label + ": [" + [for (post in found) describe(post)].join(", ") + "]");
	}

	static function describe(post:Post):String {
		return post.id + "|" + post.type.toString() + "|" + post.status.toString() + "|" + post.title + "|" + post.slug + "|" + post.link + "|"
			+ post.date.gmtText();
	}
}
