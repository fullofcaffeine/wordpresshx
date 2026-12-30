package fixture.markup;

import negative.blocks.Card;
import negative.settings.AdvancedSettings;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.Post;

/** Render functions with the wrong shape, for the block negatives. */
final class NegativeViews {
	public static function card(card:Card):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function titled(title:String):ServerMarkup {
		return <p>{title}</p>;
	}

	public static function plain(card:Card):String {
		return card.title;
	}

	public static function unlisted(card:Card, settings:AdvancedSettings):ServerMarkup {
		return <p>{card.title}{settings.signature}</p>;
	}

	public static function loaded(card:Card, posts:Array<Post>):ServerMarkup {
		return <ul><for {post in posts}><li>{post.title}</li></for></ul>;
	}

	public static function loadedTitles(card:Card, titles:Array<String>):ServerMarkup {
		return <ul><for {title in titles}><li>{title}</li></for></ul>;
	}

	public static function loadedAfterSettings(card:Card, settings:AdvancedSettings, posts:Array<Post>):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function loadedNullable(card:Card, posts:Null<Array<Post>>):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function loadedTwice(card:Card, posts:Array<Post>, more:Array<Post>):ServerMarkup {
		return <p>{card.title}</p>;
	}

	/** Not a loader: markup cannot read WordPress. */
	public static function titles(card:Card):Array<String> {
		return [card.title];
	}

	public static function superglobal(card:negative.blocks.SuperglobalCard):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function shadow(card:negative.blocks.ShadowCard):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function loadedInContext(card:Card, context:negative.blocks.CardContext, posts:Array<Post>):ServerMarkup {
		return <p>{card.title} {context.postId}</p>;
	}

	public static function contextual(card:Card, context:negative.blocks.CardContext):ServerMarkup {
		return <p>{card.title} {context.postId}</p>;
	}

	public static function optionalContent(card:Card, ?content:wordpress.hx.hxx.BlockContent):ServerMarkup {
		return <p>{card.title}</p>;
	}

	public static function contentAfterLoaded(card:Card, posts:Array<Post>, content:wordpress.hx.hxx.BlockContent):ServerMarkup {
		return <section>{content}</section>;
	}

	/** For the hook negatives: a post that a hook passes stays outside the markup package. */
	public static function excerpt(excerpt:String, post:wordpresshx.api.HookPost):ServerMarkup {
		return <p>{post.title}</p>;
	}

	public static function excerptOfRecord(excerpt:String, post:wordpresshx.api.Post):ServerMarkup {
		return <p>{post.title}</p>;
	}
}
