package themetr.markup;

import wordpress.hx.hxx.ServerMarkup;
import wordpress.hx.output.ValidatedUrl;
import wordpresshx.I18n.tr;

/** A link that may be null inside a translated text: no default makes it text, so it is refused as a link. */
final class NullableLinkInText {
	public static function more(target:Null<ValidatedUrl>):ServerMarkup {
		return <p>{tr('Read more at $target')}</p>;
	}
}
