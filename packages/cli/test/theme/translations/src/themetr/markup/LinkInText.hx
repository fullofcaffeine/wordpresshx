package themetr.markup;

import themetr.Records;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.I18n.tr;

/** The post's link inside a translated text, where it would be text and no link. */
final class LinkInText {
	public static function article(post:Entry):ServerMarkup {
		return <article><p>{tr('Read it at ${post.link}')}</p></article>;
	}
}
