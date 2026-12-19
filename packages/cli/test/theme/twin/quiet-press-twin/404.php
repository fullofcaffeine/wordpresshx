<?php get_header(); ?>
<main id="content" class="site-main">
<section class="missing" aria-labelledby="missing-title">
	<h1 id="missing-title" class="missing__title">Nothing here</h1>
	<p class="missing__note">There is nothing at this address on <?php echo esc_html( get_bloginfo( 'name' ) ); ?>. <a href="<?php echo esc_url( home_url( '/' ) ); ?>">Go to the front page</a>.</p>
	<?php
	wp_nav_menu(
		array(
			'theme_location'       => 'footer-menu',
			'container'            => 'nav',
			'container_aria_label' => __( 'Footer menu', 'quiet-press' ),
			'fallback_cb'          => 'quiet_press_twin_pages',
		)
	);
	?>
</section>
</main>
<?php
get_footer();
