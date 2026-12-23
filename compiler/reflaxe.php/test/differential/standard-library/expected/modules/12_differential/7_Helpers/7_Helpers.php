<?php

declare(strict_types=1);

class Hx_12_differential_7_Helpers {
	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function alphabetical(array $names): string {
		$sorted = $names;
		\sort( $sorted, SORT_STRING );
		return \implode( ' ', $sorted );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{featured: bool, minutes: int, title: string}> $cards Read-only list of records.
	 * @return array<int, array{featured: bool, minutes: int, title: string}> The list.
	 */
	public static function byTime(array $cards): array {
		$sorted = $cards;
		$sorted = \ReflaxePhpLibraryRuntime::sort( $sorted, static function (array $a, array $b): int {
			return $a['minutes'] <=> $b['minutes'];
		} );
		return $sorted;
	}

	public static function columns(string $given): int {
		return \max( 1, \min( 6, \ReflaxePhpLibraryRuntime::parseInt( $given ) ?? 2 ) );
	}

	public static function duration(int $minutes): string {
		$hours = (int) \floor( $minutes / 60 );
		$rest = $minutes % 60;
		return 0 === $hours ? (string) $rest . ' min' : ( 0 === $rest ? (string) $hours . ' h' : (string) $hours . ' h ' . $rest . ' min' );
	}

	public static function excerpt(string $text, int $most): string {
		$clean = \trim( $text, " \n\r\t\v\f" );
		if ( \ReflaxePhpStringRuntime::length( $clean ) <= $most ) {
			return $clean;
		}
		$kept = '';
		foreach ( \explode( ' ', $clean ) as $word ) {
			if ( \ReflaxePhpInt32Runtime::add( \ReflaxePhpStringRuntime::length( $kept ), \ReflaxePhpStringRuntime::length( $word ) ) >= $most ) {
				break;
			}
			$kept .= ( '' === $kept ? '' : ' ' ) . $word;
		}
		return ( '' === $kept ? \mb_substr( $clean, 0, $most, 'UTF-8' ) : $kept ) . '…';
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{featured: bool, minutes: int, title: string}> $cards Read-only list of records.
	 */
	public static function featured(array $cards): string {
		$none = array(
			'title'    => 'Nothing',
			'minutes'  => 0,
			'featured' => false,
		);
		$first = \array_values( \array_filter( $cards, static function (array $card): bool {
			return $card['featured'];
		} ) )[0] ?? $none;
		return $first['title'];
	}

	public static function initials(string $name): string {
		return \implode( '', \array_map( static function (string $part): string {
			return \mb_convert_case( \mb_substr( $part, 0, 1, 'UTF-8' ), MB_CASE_UPPER_SIMPLE, 'UTF-8' );
		}, \array_values( \array_filter( \explode( ' ', $name ), static function (string $part): bool {
			return '' !== $part;
		} ) ) ) );
	}

	public static function pages(int $posts, int $each): int {
		return $each > 0 ? (int) \ceil( $posts / $each ) : 0;
	}

	public static function price(int $cents): string {
		$whole = \ReflaxePhpInt32Runtime::divide( $cents, 100 );
		$rest = \max( $cents, \ReflaxePhpInt32Runtime::negate( $cents ) ) % 100;
		return $whole . '.' . \str_pad( (string) $rest, 2, '0', STR_PAD_LEFT ) . ' €';
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function sentence(array $names): string {
		$subject = \count( $names );
		if ( 0 === $subject ) {
			return 'nothing';
		} elseif ( 1 === $subject ) {
			return $names[0];
		} else {
			return \implode( ', ', \array_slice( $names, 0, -1 ) ) . ' and ' . $names[ \count( $names ) - 1 ];
		}
	}

	public static function share(int $part, int $whole): string {
		return $whole > 0 ? (int) \floor( \ReflaxePhpInt32Runtime::multiply( $part, 100 ) / $whole + 0.5 ) . '%' : 'none';
	}

	public static function show(): void {
		Hx_12_differential_5_Steps::print( self::excerpt( '  A short text.  ', 20 ) );
		Hx_12_differential_5_Steps::print( self::excerpt( 'Übergrößenträger and other long words', 16 ) );
		Hx_12_differential_5_Steps::print( self::excerpt( 'Unbreakable', 4 ) );
		Hx_12_differential_5_Steps::print( self::slug( '  Crème Brûlée, twice! ' ) );
		Hx_12_differential_5_Steps::print( self::slug( '--' ) );
		Hx_12_differential_5_Steps::print( self::initials( 'ada  king lovelace' ) . '|' . self::initials( 'émile' ) . '|' . self::initials( '' ) );
		Hx_12_differential_5_Steps::print( self::some( array(
			'tea',
			'',
			'soup',
			'stew',
			'bread',
			'jam',
		) ) );
		Hx_12_differential_5_Steps::print( self::some( array(
			'tea',
			'soup',
		) ) . '|' . self::some( array() ) );
		Hx_12_differential_5_Steps::print( self::price( 1905 ) . ' ' . self::price( 5 ) . ' ' . self::price( -250 ) );
		Hx_12_differential_5_Steps::print( self::duration( 45 ) . ', ' . self::duration( 60 ) . ', ' . self::duration( 125 ) );
		Hx_12_differential_5_Steps::print( self::alphabetical( array(
			'pear',
			'Apple',
			'fig',
			'apple',
		) ) );
		Hx_12_differential_5_Steps::print( self::sentence( array(
			'tea',
		) ) . '; ' . self::sentence( array(
			'tea',
			'soup',
		) ) . '; ' . self::sentence( array(
			'tea',
			'soup',
			'jam',
		) ) . '; ' . self::sentence( array() ) );
		$cards = array(
			array(
				'title'    => 'Stew',
				'minutes'  => 90,
				'featured' => false,
			),
			array(
				'title'    => 'Tea',
				'minutes'  => 5,
				'featured' => true,
			),
			array(
				'title'    => 'Jam',
				'minutes'  => 90,
				'featured' => true,
			),
			array(
				'title'    => 'Toast',
				'minutes'  => 5,
				'featured' => false,
			),
		);
		Hx_12_differential_5_Steps::print( \implode( ', ', \array_map( static function (array $card): string {
			return $card['title'];
		}, self::byTime( $cards ) ) ) );
		Hx_12_differential_5_Steps::print( self::featured( $cards ) . ' ' . self::featured( array() ) );
		Hx_12_differential_5_Steps::print( self::share( 1, 3 ) . ' ' . self::share( 2, 3 ) . ' ' . self::share( 1, 0 ) );
		Hx_12_differential_5_Steps::print( self::pages( 0, 10 ) . ' ' . self::pages( 10, 10 ) . ' ' . self::pages( 11, 10 ) );
		Hx_12_differential_5_Steps::print( (string) self::columns( '3' ) . self::columns( '0' ) . self::columns( '99' ) . self::columns( 'many' ) );
	}

	public static function slug(string $title): string {
		$letters = 'abcdefghijklmnopqrstuvwxyz0123456789';
		$made = '';
		foreach ( \ReflaxePhpLibraryRuntime::split( \mb_convert_case( \trim( $title, " \n\r\t\v\f" ), MB_CASE_LOWER_SIMPLE, 'UTF-8' ), '' ) as $letter ) {
			if ( ( '' === $letter || false !== \strpos( $letters, $letter ) ) ) {
				$made .= $letter;
			} elseif ( ( '' !== $made && ! ( \substr( $made, -1 ) === '-' ) ) ) {
				$made .= '-';
			}
		}
		return \substr( $made, -1 ) === '-' ? \mb_substr( $made, 0, -1, 'UTF-8' ) : $made;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function some(array $names): string {
		$filled = \array_values( \array_filter( $names, static function (string $name): bool {
			return '' !== $name;
		} ) );
		$more = \ReflaxePhpInt32Runtime::subtract( \count( $filled ), 3 );
		return \implode( ', ', \array_slice( $filled, 0, 3 ) ) . ( $more > 0 ? ' and ' . $more . ' more' : '' );
	}
}
