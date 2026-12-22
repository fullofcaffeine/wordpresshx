<?php

declare(strict_types=1);

class Hx_12_differential_5_Lists {
	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{id: int, pinned: bool, status: string, title: string}> $entries Read-only list of records.
	 */
	public static function counted(string $heading, array $entries): string {
		return $heading . ': ' . (string) \count( $entries ) . ( \count( $entries ) === 0 ? ' (empty)' : '' ) . ' ' . self::titles( $entries );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{id: int, pinned: bool, status: string, title: string}> $entries Read-only list of records.
	 */
	public static function forwarded(array $entries): string {
		return 'forwarded ' . self::titles( $entries );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{id: int, pinned: bool, status: string, title: string}> $entries Read-only list of records.
	 * @param array<int, string> $columns Read-only list of strings.
	 */
	public static function grid(array $entries, array $columns): string {
		return \implode( '; ', \array_map( static function (array $entry) use ($columns): string {
			return $entry['title'] . '=' . \implode( '|', \array_map( static function (string $column) use ($entry): string {
				return $column . ':' . $entry['status'];
			}, $columns ) );
		}, $entries ) );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{level: int, name: string}> $tasks Read-only list of records.
	 */
	public static function levels(array $tasks): string {
		return \implode( ',', \array_map( static function (array $task): string {
			return $task['name'] . '=' . (string) $task['level'] . ( 2 === $task['level'] ? '!' : '' ) . ( -1 !== $task['level'] ? '' : '?' );
		}, $tasks ) );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{audience: string, text: string}> $notices Read-only list of records.
	 */
	public static function notices(array $notices): string {
		return \implode( '; ', \array_map( static function (array $notice): string {
			return $notice['text'] . ( 'members' === $notice['audience'] ? ' (members)' : '' ) . ' for ' . $notice['audience'];
		}, $notices ) );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{id: int, pinned: bool, status: string, title: string}> $entries Read-only list of records.
	 */
	public static function pairs(array $entries): string {
		return \implode( ' ', \array_map( static function (array $left) use ($entries): string {
			return $left['title'] . '~' . \implode( ',', \array_map( static function (array $right) use ($left): string {
				return $left['status'] === $right['status'] ? $right['title'] : '-';
			}, $entries ) );
		}, $entries ) );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{id: int, pinned: bool, status: string, title: string}> $entries Read-only list of records.
	 */
	public static function rebuilt(array $entries): string {
		return \implode( ' ', \array_map( static function (array $entry): string {
			return self::single( array(
				'id'     => \ReflaxePhpInt32Runtime::add( $entry['id'], 100 ),
				'title'  => $entry['title'] . ' again',
				'status' => $entry['status'],
				'pinned' => ! $entry['pinned'],
			) );
		}, $entries ) );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{id: int, pinned: bool, status: string, title: string} $entry Read-only record.
	 */
	public static function single(array $entry): string {
		return (string) $entry['id'] . ':' . $entry['title'] . ':' . $entry['status'] . ( $entry['pinned'] ? ':pinned' : '' ) . ( 'hidden' === $entry['status'] ? ':hidden' : '' );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{label: string, weight: int}> $tags Read-only list of records.
	 */
	public static function tags(array $tags): string {
		return \implode( '', \array_map( static function (array $tag): string {
			return '[' . $tag['label'] . ' ' . (string) $tag['weight'] . ']';
		}, $tags ) );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{id: int, pinned: bool, status: string, title: string}> $entries Read-only list of records.
	 */
	public static function titles(array $entries): string {
		return '<ul>' . \implode( '', \array_map( static function (array $entry): string {
			return '<li data-id="' . (string) $entry['id'] . '">' . $entry['title'] . ( 'draft' === $entry['status'] ? ' (draft)' : '' ) . ( 'hidden' !== $entry['status'] ? '' : ' (hidden)' ) . ( 'publish' !== $entry['status'] ? '' : ' [' . $entry['status'] . ']' ) . ( $entry['pinned'] ? ' *' : '' ) . '</li>';
		}, $entries ) ) . '</ul>';
	}
}
