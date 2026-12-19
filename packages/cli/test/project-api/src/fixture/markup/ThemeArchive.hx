package fixture.markup;

import fixture.theme.ArchivePage;
import fixture.theme.Summary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeArchive {
	public static function render(posts:Array<Summary>, request:ArchivePage):ServerMarkup {
		return <section><h1>{request.archiveTitle}</h1><for {post in posts}><a href={post.link}>{post.title}</a></for>{request.pagination}</section>;
	}
}
