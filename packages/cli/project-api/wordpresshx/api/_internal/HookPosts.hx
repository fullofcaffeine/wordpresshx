package wordpresshx.api._internal;

import wordpresshx.api.HookPost;
import wordpresshx.api.Post;
import wordpresshx.api.PostOf;
import wordpresshx.api.PostType;

/*
	(Not a doc comment, which Haxe would copy into every plugin that uses it.)

	What `HookPost.as` and `HookPost.hasType` expand to, with the names that
	the macros checked. They copy the values that the hook passed; only the
	meta and the link are read. Who may read a post is no question here: the
	reads of `Posts` decide it.
 */
@:noCompletion
final class HookPosts {
	/* The post as one of `postType`, with its meta read by `meta`, or null. */
	static function typed<T>(post:HookPost, postType:String, meta:Int->T):Null<PostOf<T>> {
		#if php
		final status = post.status;
		return status == null || post.typeName != postType ? null : {
			id: post.id,
			status: status,
			title: post.title,
			slug: post.slug,
			link: wordpresshx.api._php.PhpHookPosts.link(post.id),
			date: post.date,
			authorId: post.authorId,
			parentId: post.parentId,
			menuOrder: post.menuOrder,
			modified: post.modified,
			meta: meta(post.id)
		};
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	/* The post as a blog post or a page, or null. */
	static function core(post:HookPost, postType:PostType):Null<Post> {
		#if php
		final status = post.status;
		return status == null || post.typeName != postType.toString() ? null : {
			id: post.id,
			type: postType,
			status: status,
			title: post.title,
			slug: post.slug,
			link: wordpresshx.api._php.PhpHookPosts.link(post.id),
			date: post.date,
			authorId: post.authorId,
			parentId: post.parentId,
			menuOrder: post.menuOrder,
			modified: post.modified
		};
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	static function hasType(post:HookPost, postType:String):Bool {
		#if php
		return post.typeName == postType;
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}
}
