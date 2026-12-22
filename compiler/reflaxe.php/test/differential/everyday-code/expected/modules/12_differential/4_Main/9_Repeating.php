<?php

declare(strict_types=1);

class Hx_12_differential_9_Repeating {
	public static function asked(int $count): string {
		$text = '';
		while ( true ) {
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( ! ( Hx_12_differential_5_Steps::say( $previous_count ) > Hx_12_differential_5_Steps::say( 1 ) && 'stop' !== $text ) ) {
				break;
			}
			$text .= $count;
		}
		return $text . '/' . $count;
	}

	public static function askingAfter(int $count): int {
		do {
			$unused = Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::multiply( $count, 10 ) );
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		} while ( Hx_12_differential_5_Steps::say( $count ) > 0 );
		return $count;
	}

	public static function atLeastOnce(int $count): string {
		$text = '';
		do {
			$shown = \ReflaxePhpInt32Runtime::multiply( $count, 2 );
			$text .= $shown . ' ';
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		} while ( $count > 0 );
		$shown = 'end';
		return $text . $shown;
	}

	public static function before(int $count): string {
		$text = '';
		while ( true ) {
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( 0 === $count ) {
				break;
			}
			$text .= $count;
		}
		return $text . '/' . $count;
	}

	public static function bothEnds(int $low, int $high): string {
		$text = '';
		while ( true ) {
			$previous_low = $low;
			$low = \ReflaxePhpInt32Runtime::add( $low, 1 );
			$previous_high = $high;
			$high = \ReflaxePhpInt32Runtime::subtract( $high, 1 );
			if ( $previous_low >= $previous_high ) {
				break;
			}
			$text .= $low . '-' . $high . ' ';
		}
		return $text . $low . '/' . $high;
	}

	public static function countdown(int $count): string {
		$text = '';
		while ( true ) {
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( $previous_count <= 0 ) {
				break;
			}
			$text .= $count;
		}
		return $text . '/' . $count;
	}

	public static function counting(int $count): string {
		$text = '';
		do {
			$text .= $count;
			if ( 2 === $count ) {
				break;
			}
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		} while ( $previous_count > 0 );
		return $text . '/' . $count;
	}

	public static function countingFirst(int $count): string {
		$text = '';
		do {
			for ( $index = 0; $index < 3; ++$index ) {
				if ( 1 === $index ) {
					continue;
				}
				$text .= $index;
			}
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		} while ( $count > 0 );
		return $text . '/' . $count;
	}

	public static function countingWrapped(int $count): string {
		$passes = 0;
		do {
			$passes = \ReflaxePhpInt32Runtime::add( $passes, 1 );
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		} while ( $previous_count < 0 );
		return $passes . '/' . $count;
	}

	public static function inside(int $count): string {
		$text = '';
		do {
			$inner = $count;
			do {
				$text .= $inner;
				$inner = \ReflaxePhpInt32Runtime::subtract( $inner, 1 );
			} while ( $inner > 0 );
			$text .= ';';
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		} while ( $count > 0 );
		return $text;
	}

	public static function later(int $count): string {
		if ( 1 === $count ) {
			$size = 10;
		} else {
			$size = $count;
		}
		if ( 1 === $count ) {
			$name = 'one';
			$open = true;
		} elseif ( 2 === $count ) {
			$name = 'two';
			$open = false;
		} else {
			$name = 'more';
			$open = $size > 2;
		}
		$size = \ReflaxePhpInt32Runtime::add( $size, 1 );
		return $name . $size . ( $open ? '!' : '?' );
	}

	public static function laterAndLeaving(int $count): string {
		$text = '';
		do {
			$last = $count;
			if ( 1 === $count ) {
				break;
			}
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( 3 === $count ) {
				continue;
			}
			if ( $count > 2 ) {
				$shown = 'many';
			} else {
				$shown = 'few';
			}
			$text .= $shown . ' ';
		} while ( $last > 0 );
		return $text . $last;
	}

	public static function laterInLoop(int $count): string {
		$text = '';
		for ( $index = 0; $index < $count; ++$index ) {
			if ( 1 === $index ) {
				$shown = 5;
			} else {
				$shown = $index;
			}
			$text .= $shown;
		}
		return $text;
	}

	public static function laterOrNever(int $count): string {
		if ( $count > 0 ) {
			$last = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		} else {
			return 'none';
		}
		do {
			$count = $last;
			$last = \ReflaxePhpInt32Runtime::subtract( $last, 1 );
		} while ( $count > 2 );
		return $last . '';
	}

	public static function leaving(int $count): string {
		$text = '';
		do {
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( 0 === $count % 2 ) {
				continue;
			}
			if ( 3 === $count ) {
				break;
			}
			$text .= $count;
		} while ( $count > 0 );
		return $text . '/' . $count;
	}

	public static function nested(int $count): string {
		$text = '';
		while ( true ) {
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( $previous_count <= 0 ) {
				break;
			}
			$inner = 2;
			while ( true ) {
				$previous_inner = $inner;
				$inner = \ReflaxePhpInt32Runtime::subtract( $inner, 1 );
				if ( $previous_inner <= 0 ) {
					break;
				}
				$text .= $count . '' . $inner . ' ';
			}
		}
		return $text;
	}

	public static function odd(int $count): string {
		$text = '';
		while ( true ) {
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( $previous_count <= 0 ) {
				break;
			}
			if ( 0 === $count % 2 ) {
				continue;
			}
			if ( 3 === $count ) {
				break;
			}
			$text .= $count;
		}
		return $text . '/' . $count;
	}

	public static function padded(string $text, int $length): string {
		do {
			$text .= '-';
		} while ( \ReflaxePhpStringRuntime::length( $text ) < $length );
		return $text;
	}

	public static function whileOpen(int $count, bool $open): string {
		while ( true ) {
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( ( $previous_count <= 0 || ! $open ) ) {
				break;
			}
			$open = 1 !== $count;
		}
		return '=' . $count;
	}

	public static function wrapped(int $count): int {
		$passes = 0;
		while ( true ) {
			$previous_count = $count;
			$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
			if ( $previous_count <= 0 ) {
				break;
			}
			$passes = \ReflaxePhpInt32Runtime::add( $passes, 1 );
		}
		return \ReflaxePhpInt32Runtime::add( $passes, $count );
	}

	public static function wrappedUp(int $count): string {
		$passes = 0;
		while ( true ) {
			$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
			if ( $count <= 0 ) {
				break;
			}
			$passes = \ReflaxePhpInt32Runtime::add( $passes, 1 );
		}
		return $passes . '/' . $count;
	}
}
