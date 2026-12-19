<?php
/**
 * A single post, written by hand: the external template of fixture.theme.ExternalTheme.
 *
 * @package quiet-press
 */

get_header();
?>
<main id="content" class="site-main">
<?php
while ( have_posts() ) :
	the_post();
	?>
<h1><?php echo esc_html( get_the_title() ); ?></h1>
<?php endwhile; ?>
</main>
<?php
get_footer();
