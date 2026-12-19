package fixture.markup;

import fixture.theme.ArchivePage;
import fixture.theme.Summary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeArchiveSwapped {
	public static function render(request:ArchivePage, posts:Array<Summary>):ServerMarkup {
		return <section><h1>{request.archiveTitle}</h1><for {post in posts}><p>{post.title}</p></for></section>;
	}
}
