<?php

declare(strict_types=1);

namespace Typed\Cards\Markup;

class Hx_5_typed_5_cards_6_markup_8_CardView {
	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{count: int, highlighted: bool, title: string} $card Read-only record.
	 * @param array{postId: int, postType: string, queryId: int} $context Read-only record.
	 */
	public static function render(array $card, array $context, string $content): string {
		if ( '' === $card['title'] ) {
			return '';
		} else {
			return '<section class="typed-card" data-title="' . \esc_attr( $card['title'] ) . '" data-post-type="' . \esc_attr( $context['postType'] ) . '"><h2>' . \esc_html( $card['title'] ) . '</h2><p>' . \esc_html( (string) $card['count'] ) . ' items</p>' . ( $card['highlighted'] ? '<strong>Featured</strong>' : '' ) . '<p class="typed-card__context">Post ' . \esc_html( (string) $context['postId'] ) . ' in query ' . \esc_html( (string) $context['queryId'] ) . '</p>' . $content . '</section>';
		}
	}
}
