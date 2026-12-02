<?php

declare(strict_types=1);

class Hx_10_server_hxx_8_TodoList {
	public static function badge(string $state, string $label): string {
		return '<span class="badge">' . ( $state === 'done' ? 'Done: ' . \esc_html( $label ) : ( $state === 'late' ? '<strong>Late:</strong> ' . \esc_html( $label ) : \esc_html( $label ) ) ) . '</span>';
	}

	public static function list(string $heading, array $titles, int $remaining, bool $showDone): string {
		return '<section class="todo-list"><h2>' . \esc_html( $heading ) . ' (' . \esc_html( (string) $remaining ) . ' left)</h2>' . ( $remaining === 0 ? '<p class="empty">All done</p>' : '<ul>' . \implode( '', \array_map( static function (string $title): string {
			return '<li class="todo" data-title="' . \esc_attr( $title ) . '">' . \esc_html( $title ) . '</li>';
		}, $titles ) ) . '</ul>' ) . ( $showDone ? '<a href="/todos?view=done">Show done</a>' : '' ) . '</section>';
	}

	public static function tags(array $tags, bool $highlight, int $limit): string {
		return '<div class="tags" data-limit="fixed">' . \implode( '', \array_map( static function (string $tag) use ($highlight, $limit): string {
			return ( $highlight ? '<strong>' . \esc_html( $tag ) . '</strong>' : '<span>' . \esc_html( $tag ) . '</span>' ) . '<small>' . \esc_html( (string) $limit ) . '</small>' . Hx_10_server_hxx_8_TodoCard::card( $tag, $tag );
		}, $tags ) ) . '</div>';
	}
}
