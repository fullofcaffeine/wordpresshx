package wordpresshx.api._php;

#if php
import php.Global;
import php.SuperGlobal;
import wordpresshx.api.RenderedContent;
import wordpresshx.api._internal.TypedReads;
import wordpresshx.api._php.Native;
import wordpresshx.api._php.PhpTypedReads;

/**
	The content of one post, which no other read returns.

	The rules are those of WordPress's REST posts controller. The stored text
	(`content.raw`) is for a user who may edit the post, also when a password
	protects it: it holds block comments, private notes in them, and what a
	block shows only to some visitors. The rendered HTML
	(`content.rendered`) is for a user who may read the post, and has given
	its password, if it has one (`post_password_required`).
**/
@:allow(wordpresshx.api._internal.TypedReads)
@:allow(wordpresshx.api._internal.PostParts)
@:access(wordpresshx.api._php.PhpTypedReads)
final class PhpPostContent {
	/**
		How many posts can be rendered inside each other: a post, and the posts
		that a block in it shows. When each of n posts shows all of them, a
		rendering costs n renderings. With no limit it costs more than
		(n - 1)! of them, almost a million for ten posts.
	**/
	static inline final MAX_DEPTH = 2;

	/** The IDs of the posts whose content is being rendered. No Map: it would add five files to every plugin with typed reads. */
	static final rendering:Array<Int> = [];

	static function stored(postId:Int, postTypes:Array<String>, checked:Bool):Null<String> {
		final post = registered(PhpTypedReads.known(Native.get_post(postId), postTypes));
		return post == null || (checked && !Native.current_user_can("edit_post", postId)) ? null : content(post);
	}

	/**
		`the_content` runs as in core's REST answer: on the whole stored text,
		with the post as the global one, which blocks and shortcodes read, and
		the outer post is set again afterwards. A block or shortcode in the
		content can lead back here, so the same post, and a post below
		`MAX_DEPTH`, get null.
	**/
	static function rendered(postId:Int, postTypes:Array<String>):Null<RenderedContent> {
		final value = Native.get_post(postId);
		final post = registered(PhpTypedReads.row(value, postTypes));
		if (post == null) {
			return null;
		}
		final html = render(postId, value, () -> Native.apply_filters("the_content", content(post)));
		if (html == null) {
			return null;
		}
		PhpRenderedContent.add(html, PhpPosts.text(PhpPosts.field(post.fields, "post_type")));
		return Native.renderedContent(html);
	}

	/**
		The excerpt as core's REST answer renders it, of a post that a read
		gave. For a post without an excerpt, a filter of WordPress renders the
		content, so the limits are those of `rendered`.
	**/
	static function excerpt(postId:Int):Null<RenderedContent> {
		final value = Native.get_post(postId);
		final post = Std.downcast(value, WpPost);
		if (post == null) {
			return null;
		}
		final stored = PhpPosts.text(PhpPosts.field(Native.get_object_vars(post), "post_excerpt"));
		final html = render(postId, value, () -> Native.apply_filters("the_excerpt", PhpPosts.text(Native.filterOfPost("get_the_excerpt", stored, value))));
		return html == null ? null : Native.renderedContent(html);
	}

	/** What `filters` make of the post while it is the global one, or null where the post may not be rendered. */
	static function render(postId:Int, value:NativeValue, filters:() -> NativeValue):Null<String> {
		if (rendering.length >= MAX_DEPTH || rendering.contains(postId) || Native.post_password_required(postId)) {
			return null;
		}
		rendering.push(postId);
		final outer:Null<NativeValue> = Global.isset(SuperGlobal.GLOBALS["post"]) ? SuperGlobal.GLOBALS["post"] : null;
		var html = "";
		try {
			SuperGlobal.GLOBALS["post"] = value;
			Native.setup_postdata(value);
			html = PhpPosts.text(filters());
		} catch (error:php.Throwable) {
			leave(outer);
			throw error;
		}
		leave(outer);
		return html;
	}

	/** The outer post is the global one again, also after a block or a filter that throws. */
	static function leave(outer:Null<NativeValue>):Void {
		rendering.pop();
		SuperGlobal.GLOBALS["post"] = outer;
		if (outer != null) {
			Native.setup_postdata(outer);
		}
	}

	static function content(post:PostRow):String {
		return PhpPosts.text(PhpPosts.field(post.fields, "post_content"));
	}

	/** The post, or null while its type is not registered: WordPress then cannot say who may read or edit it. */
	static function registered(post:Null<PostRow>):Null<PostRow> {
		return post != null && Native.post_type_exists(PhpPosts.text(PhpPosts.field(post.fields, "post_type"))) ? post : null;
	}
}
#end
