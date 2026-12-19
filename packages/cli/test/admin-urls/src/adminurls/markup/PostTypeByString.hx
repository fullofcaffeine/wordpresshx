package adminurls.markup;

import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

/** A post type class is named by itself, not by its name in quotes. */
final class PostTypeByString {
	public static function link(label:String):ServerMarkup {
		return <a href={PostTypes.listUrl("Task")}>{label}</a>;
	}
}
