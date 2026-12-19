package fixture.markup;

import fixture.theme.ArchivePage;
import fixture.theme.Summary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeArchiveOptional {
	public static function render(posts:Array<Summary>, ?archive:ArchivePage):ServerMarkup {
		return <ul><for {post in posts}><li>{post.title}</li></for></ul>;
	}
}
