package quiet.press.markup;

/** The list items of every list template, or a note when the Loop found no posts. A helper, which no template names. */
final class Summaries {
	public static function items(posts:Array<Summary>):ServerMarkup {
		return <div class="posts__items">
			<if {posts.length == 0}>
				<p class="posts__empty">{tr("Nothing here yet.")}</p>
			<else>
				<for {post in posts}>
					<article class={"post-summary " + post.postClass}>
						<h2 class="post-summary__title"><a href={post.link}>{post.title}</a></h2>
						<p class="post-summary__meta">{tr('No. ${post.id}, ${post.date}')}</p>
					</article>
				</for>
				<if {Reading.hasNote(posts.length, "post")}>
					<for {line in Reading.lines(posts)}>
						<p class="posts__reading">{line}</p>
					</for>
				</if>
			</if>
		</div>;
	}
}
