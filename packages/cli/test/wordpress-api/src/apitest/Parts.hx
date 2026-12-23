package apitest;

import wordpresshx.api.Post;
import wordpresshx.api.PostOf;
import wordpresshx.api.Posts;
import wordpresshx.api.WithAuthor;
import wordpresshx.api.WithFeaturedImage;
import wordpresshx.api.WithRenderedExcerpt;
#if php
import wordpresshx.api._php.PhpRenderedContent;
#end

/**
	Reads posts with their author, excerpt and featured image, by an author
	and by a parent, once per case, in a fixed order. The Driver calls it
	after `Writes`; test-wordpress-api.py holds the lines and the WordPress
	calls, written by hand.
**/
final class Parts {
	public static function run():Void {
		final shown = Posts.list(Task, {
			author: 7,
			parent: 0,
			orderBy: Modified,
			with: [Author, RenderedExcerpt, FeaturedImage("card")]
		});
		for (task in shown) {
			Sys.println("with all: " + own(task) + " by " + author(task) + ", " + excerpt(task) + ", " + image(task));
		}
		final found = Posts.listWithTotal(Post, {with: [PostPart.Author], perPage: 2, page: 2});
		Sys.println("with a total: " + [for (post in found.posts) core(post) + " by " + author(post)].join(", ")
			+ " "
			+ found.total
			+ "/"
			+ found.pages);
		final drafts = Posts.listWithoutPermissionCheck(Task, {status: Draft, with: [FeaturedImage(Large)]});
		Sys.println("drafts: " + [for (task in drafts) task.meta.due + " " + image(task)].join(", "));

		final one = Posts.find(Task, 301, {with: [FeaturedImage(Full), Author]});
		Sys.println("find 301: " + (one == null ? "null" : own(one) + " by " + author(one) + ", " + image(one)));
		final none = Posts.find(Task, 55, {with: [FeaturedImage(Full), Author, RenderedExcerpt]});
		Sys.println("find 55: " + (none == null ? "null" : own(none)));
		final page = Posts.findWithoutPermissionCheck(Page, 304, {with: [RenderedExcerpt]});
		Sys.println("find 304: " + (page == null ? "null" : core(page) + " " + excerpt(page)));

		// As from an extern or code without null safety: the list must not hold everybody's posts.
		final hidden:Null<Int> = null;
		Sys.println("no author: " + Posts.list(Task, {author: hidden}).length);
		Sys.println("no parent: " + Posts.listWithTotal(Task, {parent: hidden}).total);
		Sys.println("no author, unchecked: " + Posts.listWithoutPermissionCheck(Task, {status: Draft, author: hidden}).length);
		Sys.println("the author 0: " + Posts.list(Post, {author: 0}).length);
		final below = Posts.list(Task, {parent: 301, with: [RenderedExcerpt]});
		Sys.println("below 301: " + [for (task in below) own(task) + " " + excerpt(task)].join(", "));
		// WordPress was asked for the deleted author of 302 before.
		final gone = Posts.find(Task, 302, {with: [Author]});
		Sys.println("find 302: " + (gone == null ? "null" : own(gone) + " by " + author(gone)));

		#if php
		for (html in ["<img 301 card>", "<img 301 card onerror>", "<p>Own <b>words</b></p>"]) {
			Sys.println("own page " + html + ": " + PhpRenderedContent.isOwnPage(html));
		}
		#end
	}

	/** Also what a block in the content of a post calls (harness.php). */
	@:keep public static function nested(id:Int):String {
		final page = Posts.findWithoutPermissionCheck(Page, id, {with: [RenderedExcerpt]});
		return page == null ? "no page" : excerpt(page);
	}

	static function own(task:PostOf<Task>):String {
		return task.id
			+ "|"
			+ task.authorId
			+ "|"
			+ task.parentId
			+ "|"
			+ task.menuOrder
			+ "|"
			+ task.modified.gmtText()
			+ "|"
			+ task.meta.due;
	}

	static function core(post:Post):String {
		return post.id
			+ "|"
			+ post.type.toString()
			+ "|"
			+ post.authorId
			+ "|"
			+ post.parentId
			+ "|"
			+ post.menuOrder
			+ "|"
			+ post.modified.gmtText();
	}

	static function author(post:WithAuthor):String {
		final author = post.author;
		return author == null ? "nobody" : author.id + " " + author.name;
	}

	static function excerpt(post:WithRenderedExcerpt):String {
		final excerpt = post.renderedExcerpt;
		return excerpt == null ? "no excerpt" : Std.string(excerpt);
	}

	static function image(post:WithFeaturedImage):String {
		final image = post.featuredImage;
		return image == null ? "no image" : [
			image.id + "",
			image.url,
			image.alt,
			image.width + "x" + image.height,
			Std.string(image.html)
		].join(" ");
	}
}
