<?php

declare(strict_types=1);

class Hx_12_differential_7_Listing {
	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function again(array $names): string {
		$text = '';
		foreach ( $names as $item ) {
			$text .= $item;
		}
		for ( $item = 0; $item < 2; ++$item ) {
			$text .= $item;
		}
		foreach ( array(
			true,
		) as $item ) {
			$text .= $item ? '!' : '?';
		}
		$item = \implode( '/', $names );
		return $text . $item;
	}

	public static function between(int $first, int $last): string {
		return '(' . \implode( ' ', \array_map( static function (int $index): string {
			return $index . '';
		}, $first < $last ? \range( $first, $last - 1 ) : array() ) ) . ')' . \implode( '', \array_map( static function (int $_): string {
			return '.';
		}, $first < \ReflaxePhpInt32Runtime::subtract( $last, 1 ) ? \range( $first, \ReflaxePhpInt32Runtime::subtract( $last, 1 ) - 1 ) : array() ) );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function captured(array $names, string $mark): string {
		$text = '';
		foreach ( $names as $name ) {
			$marked = static function (string $before) use ($mark, $name): string {
				return $before . $name . $mark;
			};
			$text .= $marked( '<' ) . $marked( '>' );
		}
		return $text;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function changed(array $names): string {
		$text = '';
		foreach ( $names as $name ) {
			$name .= 'x';
			$text .= $name;
		}
		return $text . \implode( '', $names );
	}

	public static function computed(int $count): string {
		$text = '';
		foreach ( array(
			Hx_12_differential_5_Steps::say( 30 ),
			Hx_12_differential_5_Steps::say( $count ),
		) as $size ) {
			$text .= Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::add( $size, 1 ) ) . ';';
		}
		return $text;
	}

	public static function constantEnds(): string {
		return \implode( ' ', \array_map( static function (int $index): string {
			return $index . '' . $index;
		}, \range( 1, 3 ) ) ) . \implode( '', \array_map( static function (int $index): string {
			return '/' . $index;
		}, \range( -1, 0 ) ) );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $rows Read-only list of strings.
	 * @param array<int, string> $columns Read-only list of strings.
	 */
	public static function grid(array $rows, array $columns): string {
		$text = '';
		foreach ( $rows as $row ) {
			foreach ( $columns as $column ) {
				if ( ( '2' === $column && 'a' === $row ) ) {
					break;
				}
				foreach ( $rows as $other ) {
					$text .= $row . $column . $other . ' ';
				}
			}
			$text .= '|';
		}
		return $text;
	}

	public static function inClosure(string $mark): string {
		$repeated = static function (string $before) use ($mark): string {
			$text = $before;
			foreach ( array(
				'a',
				'b',
			) as $name ) {
				$text .= $name . $mark;
			}
			$left = 2;
			while ( true ) {
				$previous_left = $left;
				$left = \ReflaxePhpInt32Runtime::subtract( $left, 1 );
				if ( $previous_left <= 0 ) {
					break;
				}
				$text .= $left;
			}
			do {
				$text .= $mark;
			} while ( \ReflaxePhpStringRuntime::length( $text ) < 9 );
			return $text;
		};
		return $repeated( '-' ) . $repeated( '+' );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function joined(array $names): string {
		$text = '<';
		foreach ( $names as $name ) {
			$text .= $name . ';';
		}
		return $text . '>';
	}

	public static function mapped(int $count, bool $open): string {
		$sizes = array(
			$count,
			1,
		);
		return \implode( ',', \array_map( static function (int $index) use ($count, $open, $sizes): string {
			return ( $open ? $index : $count ) . '=' . $sizes[0] . \implode( '+', \array_map( static function (int $size) use ($index): string {
				return \ReflaxePhpInt32Runtime::multiply( $size, $index ) . '';
			}, $sizes ) );
		}, 0 < \ReflaxePhpInt32Runtime::subtract( $count, 1 ) ? \range( 0, \ReflaxePhpInt32Runtime::subtract( $count, 1 ) - 1 ) : array() ) );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{minutes: int, open: bool, title: string}> $dishes Read-only list of records.
	 * @param array{minutes: int, open: bool, title: string} $dish Read-only record.
	 */
	public static function measured(string $text, array $dishes, array $dish): string {
		return \implode( '', \array_map( static function (int $_): string {
			return 't';
		}, 0 < \ReflaxePhpStringRuntime::length( $text ) ? \range( 0, \ReflaxePhpStringRuntime::length( $text ) - 1 ) : array() ) ) . \implode( '', \array_map( static function (int $_): string {
			return 'd';
		}, 0 < \count( $dishes ) ? \range( 0, \count( $dishes ) - 1 ) : array() ) ) . \implode( '', \array_map( static function (int $_): string {
			return 'm';
		}, 0 < $dish['minutes'] ? \range( 0, $dish['minutes'] - 1 ) : array() ) );
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{minutes: int, open: bool, title: string}> $dishes Read-only list of records.
	 */
	public static function menu(array $dishes): string {
		$text = '';
		foreach ( $dishes as $dish ) {
			if ( $dish['open'] ) {
				$text .= $dish['title'] . ' ' . $dish['minutes'] . '. ';
			}
		}
		return $text;
	}

	public static function numbered(int $count): string {
		return '(' . \implode( ', ', \array_map( static function (int $index): string {
			return 'no. ' . $index;
		}, 0 < $count ? \range( 0, $count - 1 ) : array() ) ) . ')';
	}

	public static function onlyWhenAsked(int $count, bool $asked): string {
		return Hx_12_differential_5_Steps::say( 1 ) . ( $asked ? \implode( '', \array_map( static function (int $index): string {
			return '=' . Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::add( $index, 40 ) );
		}, 0 < $count ? \range( 0, $count - 1 ) : array() ) ) : 'no' ) . Hx_12_differential_5_Steps::say( 2 );
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{minutes: int, open: bool, title: string} $first Read-only record.
	 * @param array{minutes: int, open: bool, title: string} $second Read-only record.
	 */
	public static function pair(array $first, array $second): string {
		$text = '';
		foreach ( array(
			$first,
			$second,
		) as $dish ) {
			$text .= $dish['title'] . $dish['minutes'];
		}
		return $text;
	}

	public static function passed(int $count): string {
		return self::joined( \array_map( static function (int $index): string {
			return 'p' . $index;
		}, 0 < $count ? \range( 0, $count - 1 ) : array() ) ) . self::between( 0, $count );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function position(array $names, string $wanted): int {
		$index = 0;
		foreach ( $names as $name ) {
			if ( $name === $wanted ) {
				return $index;
			}
			$index = \ReflaxePhpInt32Runtime::add( $index, 1 );
		}
		return -1;
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{name: string, seats: int}> $rooms Read-only list of records.
	 */
	public static function rooms(array $rooms): string {
		$seats = 0;
		foreach ( $rooms as $room ) {
			$seats = \ReflaxePhpInt32Runtime::add( $seats, $room['seats'] );
		}
		return $seats . ' in ' . \implode( ', ', \array_map( static function (array $room): string {
			return $room['name'];
		}, $rooms ) );
	}

	public static function sizes(int $last): string {
		$sizes = array(
			1,
			2,
			$last,
		);
		$sizes[] = 9;
		$sizes[0] = 8;
		$sum = 0;
		foreach ( $sizes as $size ) {
			$sum = \ReflaxePhpInt32Runtime::add( $sum, $size );
		}
		$sizes[] = $sum;
		return $sizes[4] . ': ' . \implode( '+', \array_map( static function (int $size): string {
			return \ReflaxePhpInt32Runtime::add( $size, 1 ) . '';
		}, $sizes ) );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function some(array $names): string {
		$text = '';
		foreach ( $names as $name ) {
			if ( 'skip' === $name ) {
				continue;
			} elseif ( 'stop' === $name ) {
				break;
			} else {
				$text .= $name;
			}
			$text .= '.';
		}
		return $text;
	}

	public static function triangle(int $rows): string {
		return \implode( ';', \array_map( static function (int $row): string {
			return $row . \implode( '', \array_map( static function (int $_): string {
				return '*';
			}, 0 < \ReflaxePhpInt32Runtime::add( $row, 1 ) ? \range( 0, \ReflaxePhpInt32Runtime::add( $row, 1 ) - 1 ) : array() ) );
		}, 0 < $rows ? \range( 0, $rows - 1 ) : array() ) );
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function unread(array $names, int $count): string {
		$text = '';
		foreach ( $names as $_ ) {
			for ( $index = 0; $index < $count; ++$index ) {
				foreach ( $names as $item ) {
					$text .= '*';
				}
				$text .= \implode( '', \array_map( static function (int $_): string {
					return '.';
				}, 0 < $count ? \range( 0, $count - 1 ) : array() ) );
			}
			$end = \ReflaxePhpInt32Runtime::subtract( \ReflaxePhpStringRuntime::length( $text ), 10 );
			for ( $index_2 = 0; $index_2 < $end; ++$index_2 ) {
				$text .= '-';
			}
			$text .= '|';
		}
		return $text;
	}

	public static function written(string $name, int $size, bool $open): string {
		$text = '';
		foreach ( array(
			'a',
			$name,
			Hx_12_differential_10_Signatures::name(),
		) as $part ) {
			$text .= $part;
		}
		foreach ( array(
			1,
			$size,
			\ReflaxePhpInt32Runtime::multiply( $size, 2 ),
		) as $part ) {
			$text .= $part . ',';
		}
		foreach ( array(
			false,
			$open,
		) as $part ) {
			$text .= $part ? 'y' : 'n';
		}
		return $text . \implode( '', \array_map( static function (int $part): string {
			return '#' . $part;
		}, array(
			$size,
			0,
		) ) ) . \implode( '', \array_map( static function (bool $part): string {
			return $part ? 'Y' : 'N';
		}, array(
			$open,
			false,
		) ) );
	}
}
