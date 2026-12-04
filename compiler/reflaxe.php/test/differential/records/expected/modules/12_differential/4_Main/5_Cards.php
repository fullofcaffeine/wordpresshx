<?php

declare(strict_types=1);

class Hx_12_differential_5_Cards {
	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int} $card Read-only record.
	 */
	public static function brief(array $card): string {
		return $card['dish'] . ' in ' . (string) $card['minutes'];
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $card Read-only record.
	 */
	public static function card(array $card): string {
		return '<article><h2>' . ( $card['dish'] === '' ? 'Untitled' : $card['dish'] ) . '</h2><p>' . (string) $card['minutes'] . ' min, next ' . (string) \ReflaxePhpInt32Runtime::add( $card['minutes'], 1 ) . ( $card['vegetarian'] ? ', vegetarian' : '' ) . ', ' . Hx_12_differential_5_Cards::speed( $card ) . ', ' . (string) \ReflaxePhpStringRuntime::length( $card['dish'] ) . ' letters' . ( \strcmp( $card['dish'], 'M' ) < 0 ? ', early' : ', late' ) . '</p></article>';
	}

	public static function computed(string $dish, int $minutes): string {
		return Hx_12_differential_5_Cards::card( array(
			'dish'       => $dish . '!',
			'minutes'    => \ReflaxePhpInt32Runtime::add( \ReflaxePhpInt32Runtime::multiply( $minutes, 2 ), 1 ),
			'vegetarian' => $minutes !== 3,
		) );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $fields Read-only record.
	 */
	public static function fields(array $fields): string {
		return $fields['dish'] . ( $fields['vegetarian'] ? ' (v)' : '' ) . ' ' . (string) $fields['minutes'];
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $card Read-only record.
	 */
	public static function forwarded(array $card): string {
		return 'forwarded ' . Hx_12_differential_5_Cards::card( $card ) . ' / ' . Hx_12_differential_5_Cards::fields( $card );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, rank: int} $dish Read-only record.
	 */
	public static function joined(array $dish): string {
		return $dish['dish'] . ' ranked ' . (string) $dish['rank'];
	}

	public static function label(string $name): string {
		return $name;
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $first Read-only record.
	 * @param array{dish: string, minutes: int, vegetarian: bool} $second Read-only record.
	 */
	public static function pair(array $first, array $second): string {
		return $first['dish'] . '+' . $second['dish'] . ' = ' . (string) \ReflaxePhpInt32Runtime::add( $first['minutes'], $second['minutes'] ) . ( ( $first['vegetarian'] && ! $second['vegetarian'] ) ? ' mixed' : '' );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, rank: int} $dish Read-only record.
	 */
	public static function ranked(array $dish): string {
		return '#' . (string) $dish['rank'] . ' ' . $dish['dish'] . ' / ' . Hx_12_differential_5_Cards::joined( $dish );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $card Read-only record.
	 */
	public static function rebuilt(array $card): string {
		return Hx_12_differential_5_Cards::card( array(
			'dish'       => $card['dish'] . ' again',
			'minutes'    => \ReflaxePhpInt32Runtime::add( $card['minutes'], 1 ),
			'vegetarian' => ! $card['vegetarian'],
		) );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $card Read-only record.
	 */
	public static function speed(array $card): string {
		return $card['minutes'] > 60 ? 'slow' : ( $card['minutes'] < 0 ? 'unknown' : ( $card['vegetarian'] === true ? 'quick and green' : 'quick' ) );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $card Read-only record.
	 */
	public static function tagged(array $tags, array $card): string {
		return '<ul>' . \implode( '', \array_map( static function (string $tag) use ($card): string {
			return '<li>' . $card['dish'] . ': ' . $tag . ( $card['vegetarian'] ? ' (v)' : '' ) . '</li>';
		}, $tags ) ) . '</ul>';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{label: string, minutes: int} $timer Read-only record.
	 */
	public static function timer(array $timer): string {
		return $timer['label'] . ' for ' . (string) $timer['minutes'] . ' min';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{dish: string, minutes: int, vegetarian: bool} $card Read-only record.
	 */
	public static function titled(string $heading, array $card, int $rank, array $tags): string {
		return $heading . ' #' . (string) $rank . ': ' . $card['dish'] . ' [' . \implode( ', ', $tags ) . ']';
	}
}
