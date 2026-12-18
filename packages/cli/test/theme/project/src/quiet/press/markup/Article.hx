package quiet.press.markup;

/** One post, for `single.php`, called once for each post of the Loop. */
final class Article {
	public static function render(post:Entry):ServerMarkup {
		return <article class="entry">
			<h1 class="entry__title">{post.title}</h1>
			<p class="entry__date"><a href={post.link}>{post.date}</a></p>
			<div class="entry__content">{post.content}</div>
		</article>;
	}
}
