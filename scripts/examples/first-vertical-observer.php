<?php
/**
 * A must-use plugin that the first-vertical check installs for its German
 * step (scripts/examples/test-first-vertical.py). It records each
 * _doing_it_wrong() call, which WordPress announces with the
 * doing_it_wrong_run action whether WP_DEBUG is on or not, one line each in
 * /tmp/wordpresshx-doing-it-wrong.log. WordPress 7.0 reports a plugin's
 * translations loaded before after_setup_theme this way.
 *
 * With ?wordpresshx_translate_early=1 it calls __() for the recipe-cards
 * domain at once, before after_setup_theme, so the check can see that it
 * records the report it looks for.
 *
 * @package WordPressHx
 */

add_action(
	'doing_it_wrong_run',
	static function ( $function_name, $message ) {
		file_put_contents( '/tmp/wordpresshx-doing-it-wrong.log', $function_name . ': ' . wp_strip_all_tags( $message ) . "\n", FILE_APPEND );
	},
	10,
	2
);

if ( isset( $_GET['wordpresshx_translate_early'] ) ) {
	__( 'Vegetarian', 'recipe-cards' );
}
