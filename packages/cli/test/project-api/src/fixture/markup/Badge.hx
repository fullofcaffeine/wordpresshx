package fixture.markup;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.api.RenderedContent;

/**
	The markup package of the project API fixtures. Stock typing compiles see
	only these signatures; wphx compiles the bodies through reflaxe.php.
**/
final class Badge {
	public static function decorate(title:String, postId:Int):ServerMarkup {
		return <span class="badge" data-post={title}>{title}</span>;
	}

	public static function fromMarkup(title:ServerMarkup):ServerMarkup {
		return title;
	}

	public static function fromContent(title:RenderedContent):ServerMarkup {
		return <span>{title}</span>;
	}

	public static function plain(title:String):String {
		return title;
	}

	public static inline function label(title:String):String {
		return "[" + title + "]";
	}

	public static function respond():{final ok:Bool;} {
		return {ok: true};
	}
}
