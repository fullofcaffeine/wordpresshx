<?php
/**
 * Quiet Press Twin: Quiet Press written by hand as an ordinary classic theme,
 * the way a WordPress developer would write it without WordPressHx. The theme
 * test renders the same posts with both themes and compares the HTML.
 *
 * @package quiet-press
 */

add_action(
	'after_setup_theme',
	function () {
		add_theme_support( 'title-tag' );
		add_theme_support( 'automatic-feed-links' );
		add_theme_support( 'html5', array( 'comment-form', 'comment-list', 'search-form', 'gallery', 'caption', 'navigation-widgets' ) );
		add_theme_support( 'custom-logo' );
		add_theme_support( 'post-thumbnails' );
		add_theme_support( 'wp-block-styles' );
		add_theme_support( 'responsive-embeds' );
		register_nav_menus(
			array(
				'primary'     => __( 'Primary menu', 'quiet-press' ),
				'footer-menu' => __( 'Footer menu', 'quiet-press' ),
			)
		);
	}
);

add_action(
	'wp_enqueue_scripts',
	function () {
		wp_enqueue_style( 'wphx-quiet-press-base', get_stylesheet_uri(), array(), '1.0.0' );
		wp_enqueue_style( 'wphx-quiet-press-theme', get_theme_file_uri( 'css/theme.css' ), array( 'wphx-quiet-press-base' ), '1.0.0' );
		if ( is_singular() && comments_open() && get_option( 'thread_comments' ) ) {
			wp_enqueue_script( 'comment-reply' );
		}
	}
);

/**
 * The pages, as wp_page_menu() lists them, in a nav element labelled as the location's menu would be. Like
 * wp_page_menu(), it prints them when wp_nav_menu() was asked to print, and returns them otherwise.
 *
 * @param array $args The arguments of wp_nav_menu().
 * @return string|null
 */
function quiet_press_twin_pages( $args ) {
	$pages = wp_page_menu(
		array(
			'container'  => 'ul',
			'menu_class' => 'menu',
			'before'     => '',
			'after'      => '',
			'echo'       => false,
		)
	);
	$nav = '<nav aria-label="' . esc_attr( $args['container_aria_label'] ) . '">' . $pages . '</nav>';
	if ( ! empty( $args['echo'] ) ) {
		echo $nav; // phpcs:ignore WordPress.Security.EscapeOutput.OutputNotEscaped -- core's own page list, and an escaped label
		return null;
	}
	return $nav;
}
