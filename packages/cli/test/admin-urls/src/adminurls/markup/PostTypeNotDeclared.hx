package adminurls.markup;

import adminurls.Note;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.WordPress;

/** `postTypes` does not declare Note, so no admin screen lists its posts. */
final class PostTypeNotDeclared {
	public static function link(label:String):ServerMarkup {
		return <a href={PostTypes.newUrl(Note)}>{label}</a>;
	}
}
