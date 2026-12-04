<?php
/**
 * Front end of the Recipe card block, rendered on each page view.
 *
 * @var array $attributes Block attributes, with the block.json defaults applied.
 *
 * @package RecipeCards
 */

$dish = (string) $attributes['dish'];

printf(
	'<article %1$s><h3 class="recipe-card__dish">%2$s</h3><p class="recipe-card__time">Ready in %3$d minutes</p>%4$s</article>',
	get_block_wrapper_attributes(
		array(
			'class'     => 'recipe-card',
			'data-dish' => $dish,
		)
	),
	esc_html( $dish ),
	(int) $attributes['minutes'],
	$attributes['vegetarian'] ? '<p class="recipe-card__tag">Vegetarian</p>' : ''
);
