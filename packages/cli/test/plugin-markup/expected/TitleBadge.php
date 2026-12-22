<?php

declare(strict_types=1);

namespace Typed\News\Markup;

class Hx_5_typed_4_news_6_markup_10_TitleBadge {
	public static function card(string $heading, string $label, string $link): string {
		return '<article class="typed-card" aria-label="' . \esc_attr( $label ) . '"><h2>' . \esc_html( $heading ) . '</h2><a href="' . \esc_url( $link ) . '">Read more</a></article>';
	}

	public static function decorate(string $title, int $postId): string {
		return '<span class="typed-title" data-title="' . \esc_attr( $title ) . '" data-length="' . \esc_attr( \Typed\News\Markup\Hx_6_shared_4_Html::characters( $title ) ) . '">' . \esc_html( $title ) . ' <small>#' . \esc_html( (string) $postId ) . ' ' . \esc_html( \Typed\News\Markup\Hx_6_shared_4_Html::next( $postId ) ) . '</small></span>';
	}
}
