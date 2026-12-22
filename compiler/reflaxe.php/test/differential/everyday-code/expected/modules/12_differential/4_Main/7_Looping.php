<?php

declare(strict_types=1);

class Hx_12_differential_7_Looping {
	public static function bounds(int $first, int $last): string {
		$text = '';
		$index_start = Hx_12_differential_5_Steps::say( $first );
		$index_end = \ReflaxePhpInt32Runtime::add( Hx_12_differential_5_Steps::say( $last ), 1 );
		for ( $index = $index_start; $index < $index_end; ++$index ) {
			$text .= Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::multiply( $index, 10 ) ) . ';';
		}
		$index_end_2 = \ReflaxePhpInt32Runtime::add( $last, 1 );
		for ( $index = $first; $index < $index_end_2; ++$index ) {
			$text .= $index;
		}
		return $text;
	}

	public static function constant(string $mark): string {
		$text = '';
		for ( $index = 0; $index < 3; ++$index ) {
			$text .= $index;
		}
		for ( $_ = 0; $_ < 2; ++$_ ) {
			$text .= $mark;
		}
		return $text;
	}

	public static function last(int $first): int {
		$passes = 0;
		for ( $index = $first; $index < 2147483647; ++$index ) {
			$passes = \ReflaxePhpInt32Runtime::add( $passes, \ReflaxePhpInt32Runtime::add( \ReflaxePhpInt32Runtime::subtract( $index, $first ), 1 ) );
		}
		return $passes;
	}

	public static function literal(string $last): string {
		$text = '<';
		for ( $index = 0; $index < 2; ++$index ) {
			$text .= \implode( ' ', \array_map( static function (string $name) use ($index, $text): string {
				return \ReflaxePhpStringRuntime::length( $text ) . $name . $index;
			}, array(
				'a',
				'b',
				$last,
			) ) ) . ';';
		}
		return $text;
	}

	/**
	 * Takes each list of strings as an array.
	 *
	 * @param array<int, string> $names Read-only list of strings.
	 */
	public static function names(array $names): string {
		return \implode( ',', \array_map( static function (string $name): string {
			return 'y' === $name ? $name . '1' : $name . '2';
		}, $names ) );
	}

	public static function shrinking(int $count): string {
		$text = '';
		$index_end = $count;
		for ( $index = 0; $index < $index_end; ++$index ) {
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 2 );
			$text .= $index;
		}
		return $text . '/' . $count;
	}

	public static function skipped(int $count): string {
		$text = '';
		for ( $index = 0; $index < $count; ++$index ) {
			if ( 0 === $index % 2 ) {
				continue;
			}
			if ( $index > 6 ) {
				break;
			}
			$text .= $index;
		}
		return $text;
	}

	public static function table(int $rows, int $columns): string {
		$text = '';
		for ( $row = 0; $row < $rows; ++$row ) {
			for ( $column = 0; $column < $columns; ++$column ) {
				if ( $column > 0 ) {
					$text .= ',';
				}
				$text .= \ReflaxePhpInt32Runtime::add( \ReflaxePhpInt32Runtime::multiply( $row, $columns ), $column );
			}
			$text .= ';';
		}
		return $text;
	}

	public static function total(int $count): int {
		$sum = 0;
		for ( $index = 0; $index < $count; ++$index ) {
			$sum = \ReflaxePhpInt32Runtime::add( $sum, $index );
		}
		return $sum;
	}

	public static function twice(int $count): string {
		$text = '';
		for ( $index = 0; $index < $count; ++$index ) {
			$next = \ReflaxePhpInt32Runtime::add( $index, 1 );
			$text .= $next;
		}
		for ( $index = 0; $index < $count; ++$index ) {
			$next = \ReflaxePhpInt32Runtime::multiply( $index, 2 );
			$text .= $next;
		}
		return $text;
	}

	public static function until(int $limit, bool $stop): string {
		$count = 0;
		$done = false;
		while ( ( ! $done && $count < 10 ) ) {
			$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
			if ( ( $count === $limit && $stop ) ) {
				$done = true;
			}
		}
		while ( true ) {
			if ( $count > 11 ) {
				break;
			}
			$count = \ReflaxePhpInt32Runtime::add( $count, 5 );
		}
		return '=' . $count;
	}
}
