<?php

declare(strict_types=1);

class Hx_12_differential_5_Cards {
	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{label: string, rank: int} $badge Read-only record.
	 */
	public static function badge(array $badge): string {
		return $badge['label'] . ' #' . (string) $badge['rank'];
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, offset: int, servings: int, vegetarian: bool} $card Read-only record.
	 */
	public static function card(array $card): string {
		return '<article><h2>' . ( '' === $card['dish'] ? 'Untitled' : $card['dish'] ) . '</h2><p>' . (string) $card['minutes'] . ' min, offset ' . (string) $card['offset'] . ', next ' . (string) \ReflaxePhpInt32Runtime::add( $card['minutes'], 1 ) . ( $card['vegetarian'] ? ', vegetarian' : '' ) . ', serves ' . (string) $card['servings'] . ', ' . self::speed( $card ) . ', ' . (string) \ReflaxePhpStringRuntime::length( $card['dish'] ) . ' letters' . ( \strcmp( $card['dish'], 'M' ) < 0 ? ', early' : ', late' ) . '</p></article>';
	}

	public static function computed(string $dish, int $servings): string {
		return self::card( array(
			'dish'       => $dish . '!',
			'minutes'    => 15,
			'offset'     => -3,
			'vegetarian' => 3 !== $servings,
			'servings'   => \ReflaxePhpInt32Runtime::add( \ReflaxePhpInt32Runtime::multiply( $servings, 2 ), 1 ),
		) );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, offset: int, servings: int, vegetarian: bool} $card Read-only record.
	 */
	public static function forwarded(array $card): string {
		return 'forwarded ' . self::card( $card ) . ' / ' . self::speed( $card );
	}

	public static function label(string $name): string {
		return $name;
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, offset: int, servings: int, vegetarian: bool} $card Read-only record.
	 * @param array<int, string> $tags Read-only list of strings.
	 * @param array{text: string} $note Read-only record.
	 * @param array{label: string, rank: int} $badge Read-only record.
	 */
	public static function mixed(string $heading, array $card, int $rank, array $tags, array $note, array $badge): string {
		return $heading . ' #' . (string) $rank . ': ' . $card['dish'] . ' [' . \implode( ', ', $tags ) . '] ' . $note['text'] . ' ' . self::badge( $badge );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, offset: int, servings: int, vegetarian: bool} $first Read-only record.
	 * @param array{dish: string, minutes: int, offset: int, servings: int, vegetarian: bool} $second Read-only record.
	 */
	public static function pair(array $first, array $second): string {
		return $first['dish'] . '+' . $second['dish'] . ' = ' . (string) \ReflaxePhpInt32Runtime::add( $first['minutes'], $second['minutes'] ) . ( ( $first['vegetarian'] && ! $second['vegetarian'] ) ? ' mixed' : '' );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, offset: int, servings: int, vegetarian: bool} $card Read-only record.
	 */
	public static function speed(array $card): string {
		return $card['minutes'] > 60 ? 'slow' : ( $card['minutes'] < 0 ? 'unknown' : ( true === $card['vegetarian'] ? 'quick and green' : 'quick' ) );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array<int, string> $tags Read-only list of strings.
	 * @param array{dish: string, minutes: int, offset: int, servings: int, vegetarian: bool} $card Read-only record.
	 */
	public static function tagged(array $tags, array $card): string {
		return '<ul>' . \implode( '', \array_map( static function (string $tag) use ($card): string {
			return '<li>' . $card['dish'] . ': ' . $tag . ( $card['vegetarian'] ? ' (v)' : '' ) . '</li>';
		}, $tags ) ) . '</ul>';
	}
}
