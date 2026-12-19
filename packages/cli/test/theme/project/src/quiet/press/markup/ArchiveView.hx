package quiet.press.markup;

/** A category, tag, author or date archive, for `archive.php`, under the title WordPress gives it. */
final class ArchiveView {
	public static function render(posts:Array<Summary>, archive:ArchiveInfo):ServerMarkup {
		return <section class="posts" aria-labelledby="posts-title">
			<h1 id="posts-title" class="posts__title">{archive.archiveTitle}</h1>
			{Summaries.items(posts)}
			{archive.pagination}
		</section>;
	}
}
