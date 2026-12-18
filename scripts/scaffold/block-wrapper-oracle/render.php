<?php
/**
 * Test-only oracle for the typed-cards/card block: CardView.render's markup,
 * written by hand as a render.php, inside get_block_wrapper_attributes() with
 * the root's own class, as core documents for a dynamic block: the context
 * values that block.json's usesContext lists come from $block->context, and
 * the inner blocks' markup is $content, printed as core's own blocks print it.
 *
 * @var array    $attributes Block attributes, with the block.json defaults applied.
 * @var string   $content    The markup of the block's inner blocks.
 * @var WP_Block $block      The block being rendered.
 */

if ( '' === $attributes['title'] ) {
	return;
}
printf(
	'<section %1$s data-title="%2$s" data-post-type="%3$s"><h2>%4$s</h2><p>%5$s items</p>%6$s<p class="typed-card__context">Post %7$s in query %8$s</p>%9$s</section>',
	get_block_wrapper_attributes( array( 'class' => 'typed-card' ) ),
	esc_attr( $attributes['title'] ),
	esc_attr( (string) ( $block->context['postType'] ?? '' ) ),
	esc_html( $attributes['title'] ),
	esc_html( (string) $attributes['count'] ),
	$attributes['highlighted'] ? '<strong>Featured</strong>' : '',
	esc_html( (string) ( $block->context['postId'] ?? 0 ) ),
	esc_html( (string) ( $block->context['queryId'] ?? 0 ) ),
	$content
);
