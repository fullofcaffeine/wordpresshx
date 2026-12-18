<?php

declare(strict_types=1);

class Hx_12_differential_5_Pages {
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
			return '<li><a href="' . $entry['link'] . '">' . $entry['title'] . '</a>' . ( $entry['content'] === '' ? '(empty)' : '' . $entry['content'] ) . '</li>';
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
