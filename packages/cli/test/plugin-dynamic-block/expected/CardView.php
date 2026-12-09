<?php

declare(strict_types=1);

namespace Typed\Cards\Markup;

class Hx_5_typed_5_cards_6_markup_8_CardView {
	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{count: int, highlighted: bool, title: string} $card Read-only record.
	 */
	public static function render(array $card): string {
		if ( '' === $card['title'] ) {
			return '';
		} else {
			return '<section class="typed-card" data-title="' . \esc_attr( $card['title'] ) . '"><h2>' . \esc_html( $card['title'] ) . '</h2><p>' . \esc_html( (string) $card['count'] ) . ' items</p>' . ( $card['highlighted'] ? '<strong>Featured</strong>' : '' ) . '</section>';
		}
	}
}
