package fixture.markup;

import fixture.theme.Summary;
import wordpress.hx.hxx.ServerMarkup;

final class ThemeArchiveRaw {
	public static function render(posts:Array<Summary>, request:{final pagination:String;}):ServerMarkup {
		return <section><for {post in posts}><a href={post.link}>{post.title}</a></for><p>{request.pagination}</p></section>;
	}
}
