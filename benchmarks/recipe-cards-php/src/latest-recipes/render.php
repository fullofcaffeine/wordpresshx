<?php
/**
 * Front end of the Latest recipes block, rendered on each page view.
 *
 * @var array $attributes Block attributes, with the block.json defaults applied.
 *
 * @package RecipeCards
 */

// get_posts reads published blog posts, newest first. A count of 0 would mean its default of 5, so clamp to 1..100.
$recipes = get_posts( array( 'numberposts' => max( 1, min( 100, (int) $attributes['count'] ) ) ) );

$items = '';
foreach ( $recipes as $recipe ) {
	// The stored title, which the_title filter has not labelled.
	$items .= '<li class="latest-recipes__item">' . esc_html( $recipe->post_title ) . '</li>';
}

printf(
	'<section %1$s><h3 class="latest-recipes__title">%2$s</h3>%3$s</section>',
	get_block_wrapper_attributes( array( 'class' => 'latest-recipes' ) ),
	esc_html__( 'Latest recipes', 'recipe-cards' ),
	$recipes
		? '<ul class="latest-recipes__list">' . $items . '</ul>'
		: '<p class="latest-recipes__empty">' . esc_html__( 'No recipes yet.', 'recipe-cards' ) . '</p>'
);
