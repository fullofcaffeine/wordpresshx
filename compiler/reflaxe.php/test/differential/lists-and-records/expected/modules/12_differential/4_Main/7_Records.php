<?php

declare(strict_types=1);

class Hx_12_differential_7_Records {
	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $labels Read-only list of strings.
	 * @return array<int, array{label: string, size: int}> The list.
	 */
	public static function badges(array $labels): array {
		$badges = \array_map( static function (string $label): array {
			return array(
				'label' => $label,
				'size'  => 3,
			);
		}, $labels );
		$badges[] = array(
			'label' => 'last',
			'size'  => 9,
		);
		return $badges;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array{count: int, title: string} The record.
	 */
	public static function digest(array $names): array {
		if ( \count( $names ) === 0 ) {
			return array(
				'title' => 'Nothing',
				'count' => 0,
			);
		}
		return array(
			'title' => \implode( ' & ', $names ),
			'count' => \count( $names ),
		);
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array<int, array{minutes: int, name: string, open: bool}> The list.
	 */
	public static function dishes(array $names, int $minutes): array {
		$dishes = array();
		foreach ( $names as $name ) {
			$dish = array(
				'name'    => $name,
				'minutes' => \ReflaxePhpInt32Runtime::add( $minutes, \ReflaxePhpStringRuntime::length( $name ) ),
				'open'    => '' !== $name,
			);
			$dishes[] = $dish;
		}
		return $dishes;
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{count: int, title: string} $left Read-only record.
	 * @param array{count: int, title: string} $right Read-only record.
	 * @return array{count: int, title: string} The record.
	 */
	public static function larger(array $left, array $right): array {
		return $left['count'] >= $right['count'] ? $left : $right;
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{minutes: int, name: string, open: bool}> $dishes Read-only list of records.
	 * @return array{minutes: int, name: string, open: bool} The record.
	 */
	public static function longest(array $dishes): array {
		$longest = array(
			'name'    => 'none',
			'minutes' => 0,
			'open'    => false,
		);
		foreach ( $dishes as $dish ) {
			if ( $dish['minutes'] > $longest['minutes'] ) {
				$longest = $dish;
			}
		}
		return $longest;
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{minutes: int, name: string, open: bool}> $dishes Read-only list of records.
	 * @return array<int, array{minutes: int, name: string, open: bool}> The list.
	 */
	public static function open(array $dishes): array {
		$kept = array();
		foreach ( $dishes as $dish ) {
			if ( $dish['open'] ) {
				$kept[] = $dish;
			}
		}
		return $kept;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array<int, array{minutes: int, name: string, open: bool}> The list.
	 */
	public static function quick(array $names): array {
		return \array_map( static function (string $name): array {
			return array(
				'name'    => $name . '!',
				'minutes' => 1,
				'open'    => true,
			);
		}, $names );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{count: int, title: string} $digest Read-only record.
	 * @return array{count: int, title: string} The record.
	 */
	public static function same(array $digest): array {
		return $digest;
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{minutes: int, name: string, open: bool}> $dishes Read-only list of records.
	 */
	public static function titles(array $dishes): string {
		return \implode( ',', \array_map( static function (array $dish): string {
			return $dish['name'] . ':' . $dish['minutes'];
		}, $dishes ) );
	}
}
