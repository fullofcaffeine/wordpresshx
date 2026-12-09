<?php
/**
 * The init action and the the_title filter.
 *
 * @package RecipeCards
 */

namespace RecipeCards;

defined( 'ABSPATH' ) || exit;

add_action( 'init', __NAMESPACE__ . '\open_kitchen' );
add_filter( 'the_title', __NAMESPACE__ . '\label_recipe_title' );

/**
 * Marks the kitchen open for the rest of this request. The kitchen REST route reports it.
 */
function open_kitchen(): void {
	$GLOBALS['recipe_cards_kitchen_open'] = true;
}

/**
 * Shows a title such as "Recipe: Lemon pancakes" as "Lemon pancakes (recipe)". Other titles do not change.
 *
 * @param string $title The post title.
 * @return string
 */
function label_recipe_title( $title ) {
	$prefix = 'Recipe: ';
	if ( ! str_starts_with( $title, $prefix ) ) {
		return $title;
	}
	/* translators: %1$s: the dish, the title without its "Recipe: " prefix */
	return sprintf( _x( '%1$s (recipe)', 'post title', 'recipe-cards' ), substr( $title, strlen( $prefix ) ) );
}
