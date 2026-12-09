<?php
/**
 * The Recipe card and Latest recipes blocks.
 *
 * @package RecipeCards
 */

namespace RecipeCards;

defined( 'ABSPATH' ) || exit;

add_action( 'init', __NAMESPACE__ . '\register_blocks' );

/**
 * Registers each block from its built block.json, which names its editor script and render.php.
 */
function register_blocks(): void {
	register_block_type( dirname( __DIR__ ) . '/build/recipe' );
	register_block_type( dirname( __DIR__ ) . '/build/latest-recipes' );
}
