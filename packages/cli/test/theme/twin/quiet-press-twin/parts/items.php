<?php
/**
 * The list items of every list template, or a note when the Loop found no posts.
 *
 * @package quiet-press
 */

?>
<div class="posts__items">
	<?php if ( have_posts() ) : ?>
		<?php
		while ( have_posts() ) :
			the_post();
			?>
		<article <?php post_class( 'post-summary' ); ?>>
			<h2 class="post-summary__title"><a href="<?php echo esc_url( get_permalink() ); ?>"><?php echo esc_html( get_the_title() ); ?></a></h2>
			<p class="post-summary__meta"><?php /* translators: 1: the post's ID, 2: its date. */ echo esc_html( sprintf( __( 'No. %1$d, %2$s', 'quiet-press' ), get_the_ID(), get_the_date() ) ); ?></p>
		</article>
		<?php endwhile; ?>
		<p class="posts__reading"><?php echo esc_html( sprintf( 1 === $GLOBALS['wp_query']->post_count ? 'One post, %2$d minutes to read %3$s' : '%1$d posts, %2$d minutes to read %3$s', $GLOBALS['wp_query']->post_count, $GLOBALS['wp_query']->post_count * 3 + 1, str_repeat( '*', $GLOBALS['wp_query']->post_count * 3 + 1 ) ) ); ?></p>
	<?php else : ?>
		<p class="posts__empty"><?php esc_html_e( 'Nothing here yet.', 'quiet-press' ); ?></p>
	<?php endif; ?>
</div>
