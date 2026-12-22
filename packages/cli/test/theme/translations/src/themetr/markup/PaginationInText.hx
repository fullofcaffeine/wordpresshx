package themetr.markup;

import themetr.Records;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.I18n.tr;

/** The pagination, HTML that WordPress rendered, inside a translated text. */
final class PaginationInText {
	public static function search(posts:Array<Summary>, request:Searched):ServerMarkup {
		return <section>{tr('More results: ${request.pagination}')}</section>;
	}
}
