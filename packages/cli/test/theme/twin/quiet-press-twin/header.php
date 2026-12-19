<!doctype html>
<html <?php language_attributes(); ?>>
<head>
<meta charset="<?php bloginfo( 'charset' ); ?>">
<meta name="viewport" content="width=device-width, initial-scale=1">
<?php wp_head(); ?>
</head>
<body <?php body_class(); ?>>
<?php wp_body_open(); ?>
<a class="skip-link screen-reader-text" href="#content"><?php esc_html_e( 'Skip to content', 'quiet-press' ); ?></a>
<header class="site-header">
	<?php the_custom_logo(); ?>
	<p class="site-header__title"><a href="<?php echo esc_url( home_url( '/' ) ); ?>" rel="home"><?php echo esc_html( get_bloginfo( 'name' ) ); ?></a></p>
	<p class="site-header__tagline"><?php echo esc_html( get_bloginfo( 'description' ) ); ?></p>
	<?php
	wp_nav_menu(
		array(
			'theme_location'       => 'primary',
			'container'            => 'nav',
			'container_aria_label' => __( 'Primary menu', 'quiet-press' ),
			'fallback_cb'          => false,
		)
	);
	?>
</header>
