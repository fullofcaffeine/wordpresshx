<?php

declare(strict_types=1);

namespace Typed\Cards\Markup;

class Hx_5_typed_5_cards_6_markup_8_CardView {
	public static function render(string $title, int $count, bool $highlighted): string {
		return '<section class="typed-card" data-title="' . \esc_attr( $title ) . '"><h2>' . \esc_html( $title ) . '</h2><p>' . \esc_html( (string) $count ) . ' items</p>' . ( $highlighted ? '<strong>Featured</strong>' : '' ) . '</section>';
	}
}
