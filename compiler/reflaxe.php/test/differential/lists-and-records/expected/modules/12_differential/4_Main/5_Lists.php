<?php

declare(strict_types=1);

class Hx_12_differential_5_Lists {
	/**
	 * Returns a list as an array.
	 *
	 * @return array<int, string> The list.
	 */
	public static function chosen(bool $all): array {
		return $all ? array(
			Hx_12_differential_5_Steps::say( 'one' ),
			Hx_12_differential_5_Steps::say( 'two' ),
		) : array();
	}

	/**
	 * Returns a list as an array.
	 *
	 * @return array<int, string> The list.
	 */
	public static function down(int $from): array {
		if ( 0 === $from ) {
			return array(
				'end',
			);
		}
		$rest = self::down( \ReflaxePhpInt32Runtime::subtract( $from, 1 ) );
		$rest[] = 'up ' . $from;
		return $rest;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array<int, string> The list.
	 */
	public static function filled(array $names): array {
		$kept = array();
		foreach ( $names as $name ) {
			if ( '' !== $name ) {
				$kept[] = $name;
			}
		}
		return $kept;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array<int, string> The list.
	 */
	public static function first(array $names, int $most): array {
		$kept = array();
		foreach ( $names as $name ) {
			if ( \count( $kept ) === $most ) {
				return $kept;
			}
			$kept[] = $name;
		}
		return $kept;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array<int, int> The list.
	 */
	public static function lengths(array $names): array {
		return \array_map( static function (string $name): int {
			return \ReflaxePhpStringRuntime::length( $name );
		}, $names );
	}

	/**
	 * Returns a list as an array.
	 *
	 * @return array<int, int> The list.
	 */
	public static function pair(int $number): array {
		return array(
			$number,
			1,
		);
	}

	/**
	 * Returns a list as an array.
	 *
	 * @return array<int, string> The list.
	 */
	public static function rows(int $count): array {
		$rows = array();
		for ( $row = 0; $row < $count; ++$row ) {
			$cells = array();
			for ( $column = 0; $column < 3; ++$column ) {
				if ( $column > \ReflaxePhpInt32Runtime::add( $row, 1 ) ) {
					break;
				}
				$cells[] = $row . '.' . $column;
			}
			$rows[] = \implode( ' ', $cells );
		}
		return $rows;
	}

	/**
	 * Returns a list as an array.
	 *
	 * @return array<int, string> The list.
	 */
	public static function sized(int $size): array {
		if ( 0 === $size ) {
			return array();
		} elseif ( 1 === $size ) {
			return array(
				'one',
			);
		} else {
			$text = 'many';
			return array(
				$text,
				$text,
			);
		}
	}

	/**
	 * Returns a list as an array.
	 *
	 * @return array<int, int> The list.
	 */
	public static function squares(int $count): array {
		$result = array();
		$index = 0;
		while ( \count( $result ) < $count ) {
			$result[] = \ReflaxePhpInt32Runtime::multiply( $index, $index );
			$index = \ReflaxePhpInt32Runtime::add( $index, 1 );
		}
		return $result;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array<int, string> The list.
	 */
	public static function starred(array $names): array {
		return \array_map( static function (string $name): string {
			return '*' . $name;
		}, $names );
	}

	/**
	 * Takes each list as an array.
	 *
	 * @param array<int, int> $numbers Read-only list of numbers.
	 */
	public static function sum(array $numbers): int {
		$total = 0;
		foreach ( $numbers as $number ) {
			$total = \ReflaxePhpInt32Runtime::add( $total, $number );
		}
		return $total;
	}
}
