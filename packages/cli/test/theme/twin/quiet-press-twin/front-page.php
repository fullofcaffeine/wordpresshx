<?php get_header(); ?>
<main id="content" class="site-main">
<section class="posts" aria-labelledby="posts-title">
	<h1 id="posts-title" class="posts__title">Latest writing</h1>
	<?php get_template_part( 'parts/items' ); ?>
	<?php the_posts_pagination(); ?>
</section>
</main>
<?php
get_footer();
