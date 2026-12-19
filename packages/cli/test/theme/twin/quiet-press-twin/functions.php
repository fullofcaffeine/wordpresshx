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
		add_theme_support( 'html5', array( 'comment-form', 'comment-list', 'search-form', 'gallery', 'caption', 'style', 'script' ) );
	}
);

add_action(
	'wp_enqueue_scripts',
	function () {
		wp_enqueue_style( 'quiet-press', get_stylesheet_uri(), array(), '1.0.0' );
		wp_enqueue_style( 'quiet-press-theme', get_theme_file_uri( 'css/theme.css' ), array( 'quiet-press' ), '1.0.0' );
		if ( is_singular() && comments_open() && get_option( 'thread_comments' ) ) {
			wp_enqueue_script( 'comment-reply' );
		}
	}
);
