package quiet.press.markup;

/** Search results, for `search.php`, under the terms the visitor searched for. */
final class SearchView {
	public static function render(posts:Array<Summary>, request:SearchInfo):ServerMarkup {
		return <section class="posts" aria-labelledby="posts-title">
			<h1 id="posts-title" class="posts__title">{tr('Results for ${request.searchQuery}')}</h1>
			{Summaries.items(posts)}
			{request.pagination}
		</section>;
	}
}
