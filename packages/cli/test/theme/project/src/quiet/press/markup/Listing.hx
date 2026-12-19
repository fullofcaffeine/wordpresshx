package quiet.press.markup;

/** The posts of the Loop, for `index.php`: the home page, and every request without a template of its own. */
final class Listing {
	public static function render(posts:Array<Summary>):ServerMarkup {
		return <section class="posts" aria-labelledby="posts-title">
			<h1 id="posts-title" class="posts__title">Latest writing</h1>
			<if {posts.length == 0}>
				<p class="posts__empty">Nothing here yet.</p>
			<else>
				<for {post in posts}>
					<article class="post-summary">
						<h2 class="post-summary__title"><a href={post.link}>{post.title}</a></h2>
						<p class="post-summary__meta">No. {post.id}, {post.date}</p>
					</article>
				</for>
			</if>
		</section>;
	}
}
