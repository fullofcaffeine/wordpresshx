<?php get_header(); ?>
<main id="content" class="site-main">
<?php
while ( have_posts() ) :
	the_post();
	?>
<article <?php post_class( 'page-entry' ); ?>>
	<h1 class="page-entry__title"><?php echo esc_html( get_the_title() ); ?></h1>
	<div class="page-entry__content"><?php the_content(); ?></div>
	<?php wp_link_pages(); ?>
</article>
<?php endwhile; ?>
</main>
<?php
get_footer();
