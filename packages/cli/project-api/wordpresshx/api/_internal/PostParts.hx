package wordpresshx.api._internal;

import wordpresshx.api.ImageSize;
import wordpresshx.api.PostAuthor;
import wordpresshx.api.PostImage;
import wordpresshx.api.RenderedContent;

/*
	(Not a doc comment, which Haxe would copy into the PHP of plugins.)

	The functions that `with` of the reads of `Posts` expands to, as `TypedReads` for the reads themselves. Only a read that
	names a part calls them, so another plugin's PHP is without them. The posts were read before, so they are posts that
	the caller may have.

	For a list, `loadAuthors` and `loadImages` first read all the authors or images into WordPress's cache, each with
	two queries however many posts there are.
 */
@:noCompletion
final class PostParts {
	static function author(id:Int):Null<PostAuthor> {
		#if php
		return wordpresshx.api._php.PhpPostAuthors.read(id);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	static function renderedExcerpt(postId:Int):Null<RenderedContent> {
		#if php
		return wordpresshx.api._php.PhpPostContent.excerpt(postId);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	static function featuredImage(postId:Int, size:ImageSize):Null<PostImage> {
		#if php
		return wordpresshx.api._php.PhpPostImages.read(postId, size.toString());
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	static function loadAuthors(ids:Array<Int>):Void {
		#if php
		wordpresshx.api._php.PhpPostAuthors.load(ids);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}

	static function loadImages(postIds:Array<Int>):Void {
		#if php
		wordpresshx.api._php.PhpPostImages.load(postIds);
		#else
		throw new haxe.exceptions.NotImplementedException("wordpresshx.api has only a PHP backend");
		#end
	}
}
