package recipe.cards;

import wordpresshx.api.*;
import wordpresshx.I18n.*;

/** The answer of the public conversion route, sent as a JSON object. */
typedef Conversion = {
	final grams:Int;
	final ounces:Int;
}

/** The answer of the editors-only status route. */
typedef KitchenStatus = {
	final open:Bool;
}

/** The answer of the public latest-posts route: the site's name and its newest published posts. */
typedef LatestPosts = {
	final site:String;
	final posts:Array<Post>;
}

/** The answer of the public card route: what the settings show under each card. */
typedef CardInfo = {
	final footer:String;
	final showTime:Bool;
}

/**
	The plugin's hook callbacks, route handlers and setting sanitizer. wphx
	compiles this class to PHP and calls each method from generated WordPress
	adapters that check the argument types first.
**/
final class Kitchen {
	static inline final RECIPE_PREFIX = "Recipe: ";
	static inline final GRAMS_PER_OUNCE = 28.349523125;
	static inline final FOOTER_LENGTH = 60;
	static inline final LATEST_COUNT = 5;
	static inline final DRAFT_COUNT = 2;

	static var opened = false;

	/** `init`: WordPress has loaded every plugin, so the kitchen opens for this request. */
	public static function open():Void {
		opened = true;
	}

	/** `the_title`: "Recipe: Lemon pancakes" reads "Lemon pancakes (recipe)", with the suffix in the site's language; other titles stay as they are. */
	public static function labelRecipe(title:String):String {
		final dish = title.substr(RECIPE_PREFIX.length);
		return StringTools.startsWith(title, RECIPE_PREFIX) ? tr('$dish (recipe)', {context: "post title"}) : title;
	}

	/** `GET /recipe-cards/v1/convert/<grams>`, public: grams to whole ounces. */
	public static function convert(grams:Int):Conversion {
		return {grams: grams, ounces: Math.round(grams / GRAMS_PER_OUNCE)};
	}

	/** `GET /recipe-cards/v1/kitchen`, for users who can edit posts: whether `init` ran in this request. */
	public static function status():KitchenStatus {
		return {open: opened};
	}

	/**
		`GET /recipe-cards/v1/latest`, public: the site title and the five
		newest published blog posts, newest first. The titles are as stored,
		without `labelRecipe`, because `Posts` reads the raw title.
	**/
	public static function latest():LatestPosts {
		return {site: SiteInfo.name(), posts: Posts.list(Post, {perPage: LATEST_COUNT}).posts};
	}

	/**
		`GET /recipe-cards/v1/drafts`, for users who can edit posts: the two
		newest drafts that the current user may read. An author gets their
		own drafts, an editor or administrator everyone's.
	**/
	public static function drafts():Array<Post> {
		return Posts.list(Post, {status: Draft, perPage: DRAFT_COUNT}).posts;
	}

	/**
		`GET /recipe-cards/v1/posts/<id>`, public: a published post or page,
		or a draft or private one that the current user may read. Other
		posts, and ids that are not a post or a page, answer 404.
	**/
	public static function post(id:Int):Null<Post> {
		return Posts.find(Post, id) ?? Posts.find(Page, id);
	}

	/** `GET /recipe-cards/v1/card`, public: the footer and whether cards show the cooking time, as the settings say. */
	public static function card(settings:CardSettings):CardInfo {
		return {footer: settings.footer, showTime: settings.showTime};
	}

	/**
		The latest recipes block's loader: the newest published blog posts,
		as many as the block shows. `Posts.list` reads at least one and at
		most 100, and returns only published posts here, for every user.
	**/
	public static function newest(block:LatestRecipes):Array<Post> {
		return Posts.list(Post, {perPage: block.count}).posts;
	}

	/** The card footer setting: at most 60 characters, without edge spaces. Applying it twice gives the same text. */
	public static function cleanFooter(value:String):String {
		return StringTools.trim(value.substr(0, FOOTER_LENGTH));
	}
}
