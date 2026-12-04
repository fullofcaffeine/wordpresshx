package recipe.cards;

import wordpresshx.api.Posts;
import wordpresshx.api.SiteInfo;

/** The answer of the public conversion route, sent as a JSON object. */
typedef Conversion = {
	final grams:Int;
	final ounces:Int;
}

/** The answer of the editors-only status route. */
typedef KitchenStatus = {
	final open:Bool;
}

/** The answer of the public latest-posts route: the site's name and a summary of its newest published posts. */
typedef LatestPosts = {
	final site:String;
	final count:Int;
	final newest:String;
	final oldest:String;
}

/** The answer of the drafts route: how many of the newest drafts the user may read it returned, and the newest one's stored title. */
typedef DraftSummary = {
	final count:Int;
	final newest:String;
}

/** The answer of the public post route: whether a visitor may see the post, and if so its type, status and stored title. */
typedef PostSummary = {
	final found:Bool;
	final type:String;
	final status:String;
	final title:String;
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

	/** `the_title`: "Recipe: Lemon pancakes" reads "Lemon pancakes (recipe)"; other titles stay as they are. */
	public static function labelRecipe(title:String):String {
		return StringTools.startsWith(title, RECIPE_PREFIX) ? title.substr(RECIPE_PREFIX.length) + " (recipe)" : title;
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
		newest published blog posts, by their count and the stored titles of
		the newest and the oldest of them. The titles are as stored, without
		`labelRecipe`, because `Posts` reads the raw title.
	**/
	public static function latest():LatestPosts {
		final posts = Posts.query({limit: LATEST_COUNT});
		return {
			site: SiteInfo.name(),
			count: posts.length,
			newest: posts.length == 0 ? "" : posts[0].title,
			oldest: posts.length == 0 ? "" : posts[posts.length - 1].title
		};
	}

	/**
		`GET /recipe-cards/v1/drafts`, for users who can edit posts: the two
		newest drafts that the current user may read, by their count and the
		stored title of the newest. An author gets their own drafts, an editor
		or administrator everyone's.
	**/
	public static function drafts():DraftSummary {
		final drafts = Posts.query({status: Draft, limit: DRAFT_COUNT});
		return {count: drafts.length, newest: drafts.length == 0 ? "" : drafts[0].title};
	}

	/**
		`GET /recipe-cards/v1/posts/<id>`, public: a published post or page,
		or a draft or private one that the current user may read. Other
		posts, and ids that are not a post or a page, answer `found: false`.
	**/
	public static function post(id:Int):PostSummary {
		final post = Posts.get(id);
		if (post == null) {
			return {
				found: false,
				type: "",
				status: "",
				title: ""
			};
		}
		return {
			found: true,
			type: post.type.toString(),
			status: post.status.toString(),
			title: post.title
		};
	}

	/** `GET /recipe-cards/v1/card`, public: the footer and whether cards show the cooking time, as the settings say. */
	public static function card(settings:CardSettings):CardInfo {
		return {footer: settings.footer, showTime: settings.showTime};
	}

	/** The card footer setting: at most 60 characters, without edge spaces. Applying it twice gives the same text. */
	public static function cleanFooter(value:String):String {
		return StringTools.trim(value.substr(0, FOOTER_LENGTH));
	}
}
