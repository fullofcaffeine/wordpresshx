package themetr.markup;

import themetr.Records;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.I18n.tr;

/** The post's content, HTML that the_content() printed, inside a translated text. */
final class ContentInText {
	public static function article(post:Entry):ServerMarkup {
		return <article>{tr('${post.title}: ${post.content}')}</article>;
	}
}
