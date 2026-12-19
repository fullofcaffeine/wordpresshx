<?php
/**
 * The comments of a post: WordPress's own comment list, comment navigation and comment form,
 * and nothing for a post that needs its password, or takes no comments and has none.
 *
 * @package quiet-press
 */

if ( post_password_required() || ( ! comments_open() && ! get_comments_number() ) ) {
	return;
}
?>
<section id="comments" class="comments-area">
<?php
if ( have_comments() ) :
	?>
	<h2 class="comments-title"><?php echo esc_html( sprintf( /* translators: %s: the number of comments. */ _n( '%s comment', '%s comments', (int) get_comments_number(), 'quiet-press' ), number_format_i18n( (int) get_comments_number() ) ) ); ?></h2>
	<ol class="comment-list">
		<?php
		wp_list_comments(
			array(
				'style'      => 'ol',
				'short_ping' => true,
			)
		);
		?>
	</ol>
	<?php
	the_comments_navigation();
endif;
if ( ! comments_open() && get_comments_number() ) :
	?>
	<p class="no-comments"><?php esc_html_e( 'Comments are closed.', 'quiet-press' ); ?></p>
	<?php
endif;
comment_form();
?>
</section>
