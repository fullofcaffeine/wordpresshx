<?php

declare(strict_types=1);

class Hx_12_differential_7_Sharing {
	public static function afterThrow(): string {
		$sizes = array(
			3,
			4,
		);
		try {
			throw new \RuntimeException( 'n' . \count( $sizes ) );
		} catch ( \RuntimeException $error ) {
			$sizes[] = 5;
		}
		$sizes[] = 6;
		return \count( $sizes ) . ' ' . $sizes[2];
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{count: int, title: string} $digest Read-only record.
	 */
	public static function anotherRecord(array $digest): string {
		$text = '';
		$index_end = $digest['count'];
		for ( $index = 0; $index < $index_end; ++$index ) {
			$digest = array(
				'title' => 'b',
				'count' => 9,
			);
			$text .= $index;
		}
		$subject = $digest['title'];
		if ( 'b' === $subject ) {
			$digest = array(
				'title' => 'c',
				'count' => 1,
			);
			$text .= 'b';
		} elseif ( 'c' === $subject ) {
			$text .= 'wrong';
		}
		return $text . $digest['title'];
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function copied(array $names): string {
		$own = $names;
		$own[] = 'pie';
		return \count( $names ) . ' ' . \count( $own );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function early(array $names, bool $stop): string {
		return (string) \count( self::taken( $names, $stop ) );
	}

	public static function grown(): string {
		$names = array(
			'a',
			'b',
		);
		$index_end = \count( $names );
		for ( $index = 0; $index < $index_end; ++$index ) {
			$names[] = 'c' . $index;
		}
		while ( \count( $names ) < 6 ) {
			$names[] = 'd';
		}
		do {
			$names[] = 'e';
		} while ( \count( $names ) < 3 );
		return \implode( '', $names );
	}

	public static function kept(): string {
		$last = array();
		for ( $index = 0; $index < 3; ++$index ) {
			$row = array(
				'row',
			);
			$row[] = (string) $index;
			if ( 1 === $index ) {
				$last = $row;
				continue;
			}
			$row[] = 'end';
		}
		return \implode( ' ', $last );
	}

	public static function loopedCopy(): string {
		$names = array(
			'a',
			'b',
		);
		foreach ( $names as $name ) {
			$names[] = $name . $name;
		}
		return \implode( ',', $names );
	}

	public static function numbers(): string {
		$sizes = array(
			1,
			2,
		);
		for ( $index = 0; $index < 2; ++$index ) {
			$sizes[] = $index;
		}
		$sizes[1] = 7;
		$shared = $sizes;
		return $shared[1] . ' ' . \count( $shared );
	}

	public static function ownAnswer(): string {
		$names = array(
			'a',
		);
		$names[] = \implode( '', Hx_12_differential_5_Lists::first( $names, 9 ) ) . Hx_12_differential_7_Records::digest( $names )['count'];
		$names[] = Hx_12_differential_7_Records::digest( $names )['title'];
		return \implode( ',', $names );
	}

	public static function ownValue(): string {
		$count = 4;
		$names = array(
			Hx_12_differential_5_Steps::say( 'first' ),
		);
		$names[] = \implode( '', $names ) . \count( $names );
		$names[] = Hx_12_differential_5_Steps::say( 'last' ) . $count . \count( $names );
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		return \implode( ',', $names ) . $count;
	}

	public static function reset(int $count): string {
		$line = array();
		$text = '';
		for ( $index = 0; $index < $count; ++$index ) {
			if ( \count( $line ) === 2 ) {
				$text .= \implode( '+', $line ) . ';';
				$line = array();
			}
			$line[] = (string) $index;
		}
		return $text . \implode( '+', $line );
	}

	public static function swapped(): string {
		$left = array(
			'l',
		);
		$right = array(
			'r',
			'r',
		);
		$held = $left;
		$left = $right;
		$right = $held;
		return \implode( '', $left ) . \implode( '', $right ) . \count( $held );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 * @return array<int, string> The list.
	 */
	public static function taken(array $names, bool $stop): array {
		$own = $names;
		if ( $stop ) {
			return $own;
		}
		$own[] = 'more';
		return $own;
	}
}
