<?php get_header(); ?>
<main id="content" class="site-main">
<section class="posts" aria-labelledby="posts-title">
	<h1 id="posts-title" class="posts__title">Results for <?php echo esc_html( get_search_query( false ) ); ?></h1>
	<?php get_template_part( 'parts/items' ); ?>
	<?php the_posts_pagination(); ?>
</section>
</main>
<?php
get_footer();
