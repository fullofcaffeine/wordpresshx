<?php get_header(); ?>
<main id="content" class="site-main">
<section class="missing" aria-labelledby="missing-title">
	<h1 id="missing-title" class="missing__title"><?php esc_html_e( 'Nothing here', 'quiet-press' ); ?></h1>
	<p class="missing__note"><?php /* translators: %1$s: the site's name. */ echo esc_html( sprintf( __( 'There is nothing at this address on %1$s.', 'quiet-press' ), get_bloginfo( 'name' ) ) ); ?> <a href="<?php echo esc_url( home_url( '/' ) ); ?>"><?php esc_html_e( 'Go to the front page', 'quiet-press' ); ?></a></p>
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
