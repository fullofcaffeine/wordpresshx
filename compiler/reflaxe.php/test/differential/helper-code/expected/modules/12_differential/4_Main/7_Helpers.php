<?php

declare(strict_types=1);

class Hx_12_differential_7_Helpers {
	public static function counted(int $limit): string {
		return (string) self::total( $limit );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function dashed(array $names): string {
		return \implode( ', ', \array_map( static function (string $name): string {
			return '- ' . $name;
		}, $names ) );
	}

	public static function ends(int $first, int $last): string {
		return (string) self::outer( $first, $last );
	}

	public static function isLarge(int $count): bool {
		if ( $count > 30 ) {
			return true;
		} else {
			return false;
		}
	}

	public static function kind(string $name): string {
		return 'a' === $name ? 'first' : ( '' === $name ? 'empty' : ( 'b' !== $name ? 'other ' . $name : 'second' ) );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function listed(array $names, string $last): string {
		return \implode( ', ', $names ) . ' and ' . $last;
	}

	public static function outer(int $first, int $last): int {
		$bounds = array(
			$first,
			$last,
		);
		$bounds[] = self::plus( $first, $last );
		$bounds[0] = $bounds[2];
		return \ReflaxePhpInt32Runtime::add( \ReflaxePhpInt32Runtime::multiply( $bounds[0], 100 ), $bounds[1] );
	}

	public static function plus(int $left, int $right): int {
		return \ReflaxePhpInt32Runtime::add( $left, $right );
	}

	public static function quoted(string $text): string {
		return '<p>' . $text . "</p>\nend";
	}

	public static function same(int $count): string {
		$whole = self::twice( $count ) === $count ? 'same' : 'different';
		$rest = ( $count % 4 ) === self::twice( 1 ) ? 'two left' : 'not two left';
		$calls = self::twice( $count ) === self::plus( $count, $count ) ? 'equal' : 'unequal';
		return $whole . ', ' . $rest . ', ' . $calls;
	}

	public static function sized(bool $wide, string $name): string {
		$size = 0;
		if ( $wide ) {
			$size = 2;
		} else {
			$size = 1;
		}
		$rank = 0;
		if ( 'a' === $name ) {
			$rank = 10;
		} else {
			$rank = 20;
		}
		return (string) \ReflaxePhpInt32Runtime::add( $size, $rank );
	}

	public static function sizes(int $count): string {
		if ( 0 === $count ) {
			return 'none';
		} elseif ( 0 === $count % 7 ) {
			return 'weeks';
		} elseif ( $count < 0 ) {
			return 'negative ' . (string) \ReflaxePhpInt32Runtime::negate( $count );
		} elseif ( ( 1 !== $count && self::isLarge( $count ) ) ) {
			return 'large';
		} else {
			return 'small';
		}
	}

	public static function sum(int $left, int $right): string {
		return (string) self::plus( $left, $right );
	}

	public static function total(int $limit): int {
		$index = 0;
		$sum = 0;
		while ( $index < $limit ) {
			$sum = \ReflaxePhpInt32Runtime::add( $sum, $index );
			$index = \ReflaxePhpInt32Runtime::add( $index, 1 );
		}
		return $sum;
	}

	public static function twice(int $value): int {
		return \ReflaxePhpInt32Runtime::multiply( $value, 2 );
	}
}
