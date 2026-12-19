<?php get_header(); ?>
<main id="content" class="site-main">
<section class="posts" aria-labelledby="posts-title">
	<h1 id="posts-title" class="posts__title">Latest writing</h1>
	<?php if ( have_posts() ) : ?>
		<?php
		while ( have_posts() ) :
			the_post();
			?>
		<article class="post-summary">
			<h2 class="post-summary__title"><a href="<?php echo esc_url( get_permalink() ); ?>"><?php echo esc_html( get_the_title() ); ?></a></h2>
			<p class="post-summary__meta">No. <?php echo esc_html( (string) get_the_ID() ); ?>, <?php echo esc_html( get_the_date() ); ?></p>
		</article>
		<?php endwhile; ?>
	<?php else : ?>
		<p class="posts__empty">Nothing here yet.</p>
	<?php endif; ?>
</section>
</main>
<?php
get_footer();
