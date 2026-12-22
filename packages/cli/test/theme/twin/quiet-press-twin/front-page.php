<?php get_header(); ?>
<main id="content" class="site-main">
<section class="posts" aria-labelledby="posts-title">
	<h1 id="posts-title" class="posts__title"><?php esc_html_e( 'Latest writing', 'quiet-press' ); ?></h1>
	<?php get_template_part( 'parts/items' ); ?>
	<?php the_posts_pagination(); ?>
</section>
</main>
<?php
get_footer();
