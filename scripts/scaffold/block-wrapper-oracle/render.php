<?php
/**
 * Test-only oracle for the typed-cards/card block: CardView.render's markup,
 * written by hand as a render.php, inside get_block_wrapper_attributes() with
 * the root's own class, as core documents for a dynamic block.
 *
 * @var array $attributes Block attributes, with the block.json defaults applied.
 */

if ( '' === $attributes['title'] ) {
	return;
}
printf(
	'<section %1$s data-title="%2$s"><h2>%3$s</h2><p>%4$s items</p>%5$s</section>',
	get_block_wrapper_attributes( array( 'class' => 'typed-card' ) ),
	esc_attr( $attributes['title'] ),
	esc_html( $attributes['title'] ),
	esc_html( (string) $attributes['count'] ),
	$attributes['highlighted'] ? '<strong>Featured</strong>' : ''
);
