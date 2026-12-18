<?php

declare(strict_types=1);

class Hx_12_differential_5_Pages {
	public static function anchor(string $link, string $text): string {
		return '<a href="' . $link . '">' . $text . '</a>';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{link: string, title: string} $card Read-only record.
	 */
	public static function card(array $card): string {
		return '<p>' . $card['title'] . ' ' . Hx_12_differential_5_Pages::anchor( $card['link'], 'open' ) . '</p>';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{content: string, link: string, title: string} $entry Read-only record.
	 */
	public static function entry(array $entry): string {
		$html = '' . $entry['content'];
		return '<a href="' . $entry['link'] . '">' . $entry['title'] . '</a>' . $html . ' (' . (string) \ReflaxePhpStringRuntime::length( $html ) . ')';
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{content: string, link: string, title: string}> $entries Read-only list of records.
	 */
	public static function list(array $entries): string {
		return \count( $entries ) === 0 ? '<p>No posts</p>' : '<ul>' . \implode( '', \array_map( static function (array $entry): string {
			return '<li>' . Hx_12_differential_5_Pages::anchor( $entry['link'], $entry['title'] ) . ( $entry['content'] === '' ? '(empty)' : '' . $entry['content'] ) . '</li>';
		}, $entries ) ) . '</ul>';
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{content: string, link: string, title: string}> $entries Read-only list of records.
	 */
	public static function sameLinks(array $entries): string {
		return \implode( ' ', \array_map( static function (array $left) use ($entries): string {
			return $left['title'] . '~' . \implode( ',', \array_map( static function (array $right) use ($left): string {
				return $left['link'] === $right['link'] ? $right['title'] : '-';
			}, $entries ) );
		}, $entries ) );
	}
}
