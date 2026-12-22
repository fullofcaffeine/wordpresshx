<?php

declare(strict_types=1);

class Hx_12_differential_10_Signatures {
	public static function chosen(?string $left, ?string $right): ?string {
		return null === $left ? $right : $left;
	}

	public static function count(): int {
		return 3;
	}

	public static function factorial(int $count, string $mark): int {
		return $count < 2 ? 1 : \ReflaxePhpInt32Runtime::multiply( $count, self::factorial( \ReflaxePhpInt32Runtime::subtract( $count, 1 ), $mark ) );
	}

	public static function fits(int $columns, string $title): bool {
		return \ReflaxePhpStringRuntime::length( $title ) <= $columns;
	}

	public static function found(int $count, string $text): ?string {
		if ( 0 === $count ) {
			return null;
		}
		return $text;
	}

	public static function inferred(int $count): ?string {
		$text = $count > 0 ? 'text' : null;
		return $text;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function isList(array $names, string $separator, string $expected): bool {
		return \implode( $separator, $names ) === $expected;
	}

	public static function isOpen(): bool {
		return self::count() > 2;
	}

	public static function isPage(string $kind, bool $open, int $parent): bool {
		return ( ( 'page' === $kind && $open ) && 0 === $parent );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{minutes: int, open: bool, title: string} $dish Read-only record.
	 */
	public static function isQuick(array $dish, int $most): bool {
		return ( ! $dish['open'] && $dish['minutes'] <= $most );
	}

	public static function known(int $count, ?string $text): int {
		return null !== $text ? $count : \ReflaxePhpInt32Runtime::negate( $count );
	}

	public static function limited(int $most, string $text): bool {
		return \ReflaxePhpStringRuntime::length( $text ) > $most;
	}

	public static function longest(string $title, int $least, bool $wide): int {
		$length = \ReflaxePhpStringRuntime::length( $title ) > $least ? \ReflaxePhpStringRuntime::length( $title ) : $least;
		return self::width( $length, $wide );
	}

	public static function name(): string {
		return 'Quiet';
	}

	public static function orElse(?string $text, string $other): string {
		return null === $text ? $other : 'text';
	}

	public static function padded(string $text, int $columns = 2, bool $wide = false): int {
		return self::width( \ReflaxePhpInt32Runtime::add( \ReflaxePhpStringRuntime::length( $text ), $columns ), $wide );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{minutes: int, open: bool, title: string}> $dishes Read-only list of records.
	 */
	public static function places(array $dishes, int $each): int {
		return \ReflaxePhpInt32Runtime::multiply( \count( $dishes ), $each );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{minutes: int, open: bool, title: string} $dish Read-only record.
	 */
	public static function weight(array $dish, int $factor): int {
		return \ReflaxePhpInt32Runtime::add( \ReflaxePhpInt32Runtime::multiply( $dish['minutes'], $factor ), \ReflaxePhpStringRuntime::length( $dish['title'] ) );
	}

	public static function width(int $columns, bool $wide): int {
		return $wide ? \ReflaxePhpInt32Runtime::add( $columns, 1 ) : $columns;
	}

	public static function word(bool $flag): string {
		return $flag ? 'yes ' : 'no ';
	}
}
