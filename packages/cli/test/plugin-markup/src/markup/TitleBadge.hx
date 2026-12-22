package typed.news.markup;

import shared.Html;
import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.ValidatedUrl;

/**
	Server HXX in a plugin's markup package. wphx compiles this package
	through reflaxe.php into the plugin's public PHP; the plugin registers
	`decorate` on `the_title` in its Site declaration.
**/
final class TitleBadge {
	/** The post title as element text and as an attribute, next to values from a shared helper. */
	public static function decorate(title:String, postId:Int):ServerMarkup {
		return <span class="typed-title" data-title={title} data-length={Html.characters(title)}>{title} <small>#{postId} {Html.next(postId)}</small></span>;
	}

	/** Text, an ordinary attribute, and a URL attribute, each from a parameter. */
	public static function card(heading:String, label:String, link:ValidatedUrl):ServerMarkup {
		return <article class="typed-card" aria-label={label}><h2>{heading}</h2><a href={link}>Read more</a></article>;
	}
}
