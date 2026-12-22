package quiet.press.markup;

/** The posts of the Loop, for `index.php`: the page of posts when the front page is a static page, and every request without a template of its own. */
final class Listing {
	public static function render(posts:Array<Summary>, request:Paged):ServerMarkup {
		return <section class="posts" aria-labelledby="posts-title">
			<h1 id="posts-title" class="posts__title">{tr("All writing")}</h1>
			{Summaries.items(posts)}
			{request.pagination}
		</section>;
	}
}
