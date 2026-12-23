<?php

declare(strict_types=1);

class ReflaxePhpLibraryRuntime {
	public static function charAt(string $text, int $index): string {
		return $index < 0 ? '' : \mb_substr( $text, $index, 1, 'UTF-8' );
	}

	public static function indexOf(string $text, string $part): int {
		if ( '' === $part ) {
			return 0;
		}
		$bytes = \strpos( $text, $part );
		return false === $bytes ? -1 : \mb_strlen( \substr( $text, 0, $bytes ), 'UTF-8' );
	}

	/**
	 * Finds a value in a list.
	 *
	 * @param array<int, mixed> $list The list.
	 * @param mixed $value The value to find.
	 * @return int Its index, or -1.
	 */
	public static function listIndexOf(array $list, $value): int {
		$index = \array_search( $value, $list, true );
		return false === $index ? -1 : (int) $index;
	}

	/**
	 * Takes the elements between two places.
	 *
	 * @param array<int, mixed> $list The list.
	 * @return array<int, mixed> The elements.
	 */
	public static function listSlice(array $list, int $start, int $end): array {
		if ( $start < 0 ) {
			$start = \max( 0, \count( $list ) + $start );
		}
		if ( $end < 0 ) {
			$end = \max( 0, \count( $list ) + $end );
		}
		return \array_slice( $list, $start, \max( 0, $end - $start ) );
	}

	public static function lpad(string $text, string $padding, int $length): string {
		$missing = $length - \mb_strlen( $text, 'UTF-8' );
		if ( '' === $padding || $missing <= 0 ) {
			return $text;
		}
		return \str_repeat( $padding, (int) \ceil( $missing / \mb_strlen( $padding, 'UTF-8' ) ) ) . $text;
	}

	public static function parseInt(string $text): ?int {
		if ( PHP_INT_SIZE !== 8 ) {
			throw new \RuntimeException( 'reflaxe.php Int32 runtime requires 64-bit PHP' );
		}
		if ( 1 !== \preg_match( '/^[ \\t\\n\\r\\x0b\\x0c]*([+-]?)(?:0x([0-9a-f]+)|(?!0x)([0-9]+))/i', $text, $parts ) ) {
			return null;
		}
		if ( '' === $parts[2] ) {
			$number = (int) ( $parts[1] . ( $parts[3] ?? '' ) );
			return ( ( $number ) << 32 ) >> 32 === $number ? $number : null;
		}
		$digits = \ltrim( $parts[2], '0' );
		if ( \strlen( $digits ) > 8 ) {
			return null;
		}
		$number = (int) \hexdec( $digits );
		return ( ( '-' === $parts[1] ? - $number : $number ) << 32 ) >> 32;
	}

	public static function shiftLeft(int $value, int $count): int {
		if ( PHP_INT_SIZE !== 8 ) {
			throw new \RuntimeException( 'reflaxe.php Int32 runtime requires 64-bit PHP' );
		}
		return ( ( $value << ( $count & 31 ) ) << 32 ) >> 32;
	}

	public static function shiftRight(int $value, int $count): int {
		return $value >> ( $count & 31 );
	}

	public static function shiftRightUnsigned(int $value, int $count): int {
		if ( PHP_INT_SIZE !== 8 ) {
			throw new \RuntimeException( 'reflaxe.php Int32 runtime requires 64-bit PHP' );
		}
		return ( ( ( $value & ( ( 1 << 32 ) - 1 ) ) >> ( $count & 31 ) ) << 32 ) >> 32;
	}

	/**
	 * Sorts a list and keeps equal elements in their order.
	 *
	 * @param array<int, mixed> $list The list.
	 * @return array<int, mixed> The sorted list.
	 */
	public static function sort(array $list, callable $compare): array {
		$positions = \array_keys( $list );
		\usort( $positions, static function (int $left, int $right) use ($list, $compare): int {
			$order = $compare( $list[ $left ], $list[ $right ] );
			return 0 === $order ? $left - $right : $order;
		} );
		$sorted = array();
		foreach ( $positions as $position ) {
			$sorted[] = $list[ $position ];
		}
		return $sorted;
	}

	/**
	 * Splits a text, into its characters when the separator has none.
	 *
	 * @return array<int, string> The parts.
	 */
	public static function split(string $text, string $separator): array {
		if ( '' !== $separator ) {
			return \explode( $separator, $text );
		}
		$characters = \preg_split( '//u', $text, -1, PREG_SPLIT_NO_EMPTY );
		if ( false === $characters ) {
			throw new \RuntimeException( 'reflaxe.php library runtime received invalid UTF-8' );
		}
		return $characters;
	}

	public static function substring(string $text, int $start, int $end): string {
		$start = \max( 0, $start );
		$end = \max( 0, $end );
		return \mb_substr( $text, \min( $start, $end ), \abs( $end - $start ), 'UTF-8' );
	}
}
