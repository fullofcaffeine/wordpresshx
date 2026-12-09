<?php
/**
 * Front end of the Recipe card block, rendered on each page view.
 *
 * @var array $attributes Block attributes, with the block.json defaults applied.
 *
 * @package RecipeCards
 */

$dish = (string) $attributes['dish'];
// The settings are registered only in the admin, so the defaults are passed here too.
$footer    = (string) get_option( 'recipe_cards_footer', 'Cooked with Recipe Cards' );
$show_time = (bool) get_option( 'recipe_cards_show_time', true );

printf(
	'<article %1$s><h3 class="recipe-card__dish">%2$s</h3>%3$s%4$s%5$s</article>',
	get_block_wrapper_attributes(
		array(
			'class'     => 'recipe-card',
			'data-dish' => $dish,
		)
	),
	esc_html( $dish ),
	$show_time ? '<p class="recipe-card__time">' . esc_html(
		sprintf(
			/* translators: %1$d: the cooking time in minutes */
			_n( 'Ready in %1$d minute', 'Ready in %1$d minutes', (int) $attributes['minutes'], 'recipe-cards' ),
			(int) $attributes['minutes']
		)
	) . '</p>' : '',
	/* translators: a tag on a recipe card */
	$attributes['vegetarian'] ? '<p class="recipe-card__tag">' . esc_html__( 'Vegetarian', 'recipe-cards' ) . '</p>' : '',
	'' !== $footer ? '<p class="recipe-card__footer">' . esc_html( $footer ) . '</p>' : ''
);
