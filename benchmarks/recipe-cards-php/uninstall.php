<?php
/**
 * Deletes the plugin's two options, on every site of a network, when a site owner deletes the plugin.
 *
 * @package RecipeCards
 */

defined( 'WP_UNINSTALL_PLUGIN' ) || exit;

$recipe_cards_options = array( 'recipe_cards_footer', 'recipe_cards_show_time' );
$recipe_cards_sites   = is_multisite() ? get_sites( array( 'fields' => 'ids', 'number' => 0 ) ) : array( 0 );

foreach ( $recipe_cards_sites as $recipe_cards_site ) {
	if ( $recipe_cards_site ) {
		switch_to_blog( $recipe_cards_site );
	}
	foreach ( $recipe_cards_options as $recipe_cards_option ) {
		delete_option( $recipe_cards_option );
	}
	if ( $recipe_cards_site ) {
		restore_current_blog();
	}
}
