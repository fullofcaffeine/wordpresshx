package themetr.markup;

import themetr.Records;
import wordpress.hx.hxx.ServerMarkup;
import wordpresshx.I18n.tr;
import wordpresshx.I18n.trn;

/**
	What a theme template translates: its own text, with the `String` and
	`Int` values of its records and the number of posts, while the HTML and
	the links of the records stay in the markup next to the text.
**/
final class Translated {
	public static function search(posts:Array<Summary>, request:Searched):ServerMarkup {
		return <section>
			<h1>{tr('Results for ${request.searchQuery}')}</h1>
			<p>{trn(posts.length, 'One post on this page', '${posts.length} posts on this page')}</p>
			<for {post in posts}>
				<p><a href={post.link}>{post.title}</a> {tr('No. ${post.id}, ${post.date}')}</p>
			</for>
			{request.pagination}
		</section>;
	}

	public static function article(post:Entry):ServerMarkup {
		return <article>
			<h1>{post.title}</h1>
			<p>{tr('Posted on ${post.date}')}</p>
			<div>{post.content}</div>
			<a href={post.link}>{tr("Permalink", {context: "noun"})}</a>
		</article>;
	}

	public static function footer(site:Colophon):ServerMarkup {
		return <footer>{tr('${site.name} is written in Haxe.', {comment: "The name of the site"})}</footer>;
	}
}
