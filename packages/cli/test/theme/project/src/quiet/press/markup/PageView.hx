package quiet.press.markup;

/** One page, for `page.php`. */
final class PageView {
	public static function render(post:PageEntry):ServerMarkup {
		return <article class={"page-entry " + post.postClass}>
			<h1 class="page-entry__title">{post.title}</h1>
			<div class="page-entry__content">{post.content}</div>
			{post.pageLinks}
		</article>;
	}
}
