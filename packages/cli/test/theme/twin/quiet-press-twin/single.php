<?php get_header(); ?>
<main id="content" class="site-main">
<?php
while ( have_posts() ) :
	the_post();
	?>
<article class="entry">
	<h1 class="entry__title"><?php echo esc_html( get_the_title() ); ?></h1>
	<p class="entry__date"><a href="<?php echo esc_url( get_permalink() ); ?>"><?php echo esc_html( get_the_date() ); ?></a></p>
	<div class="entry__content"><?php the_content(); ?></div>
</article>
<?php endwhile; ?>
</main>
<?php
get_footer();
