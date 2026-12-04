<?php
/**
 * The Recipe card block.
 *
 * @package RecipeCards
 */

namespace RecipeCards;

defined( 'ABSPATH' ) || exit;

add_action( 'init', __NAMESPACE__ . '\register_recipe_block' );

/**
 * Registers the block from its built block.json, which names the editor script and render.php.
 */
function register_recipe_block(): void {
	register_block_type( dirname( __DIR__ ) . '/build/recipe' );
}
