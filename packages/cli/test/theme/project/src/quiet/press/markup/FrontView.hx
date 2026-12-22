package quiet.press.markup;

/** The front page, for `front-page.php`: the latest posts, or the one static page that the site shows there instead. */
final class FrontView {
	public static function render(posts:Array<Summary>, request:Paged):ServerMarkup {
		return <section class="posts" aria-labelledby="posts-title">
			<h1 id="posts-title" class="posts__title">{tr("Latest writing")}</h1>
			{Summaries.items(posts)}
			{request.pagination}
		</section>;
	}
}
