<?php

declare(strict_types=1);

class Hx_12_differential_9_Switching {
	public static function assigned(int $count): int {
		if ( 1 === $count ) {
			$value = 10;
		} elseif ( 2 === $count ) {
			$double = \ReflaxePhpInt32Runtime::multiply( $count, 2 );
			$value = \ReflaxePhpInt32Runtime::add( $double, 1 );
		} else {
			$value = 0;
		}
		if ( 1 === $count ) {
			$value = \ReflaxePhpInt32Runtime::add( $value, 100 );
		} elseif ( 3 === $count ) {
			$value = \ReflaxePhpInt32Runtime::add( $value, 300 );
		} else {
			$value = \ReflaxePhpInt32Runtime::add( $value, 0 );
		}
		return $value;
	}

	public static function called(int $count): string {
		$subject = \ReflaxePhpInt32Runtime::add( Hx_12_differential_5_Steps::say( $count ), 1 );
		if ( 1 === $subject ) {
			return 'one';
		} elseif ( 2 === $subject ) {
			return 'two';
		} else {
			$other = $subject;
			return 'other ' . $other;
		}
	}

	public static function guarded(int $count, bool $open): string {
		if ( 0 === $count ) {
			return $open ? 'open ' : 'closed ';
		} else {
			$large = $count;
			return $large > 5 ? 'large ' : 'small ';
		}
	}

	public static function inLoop(int $count): string {
		$text = '';
		for ( $index = 0; $index < $count; ++$index ) {
			if ( 1 === $index ) {
				continue;
			} elseif ( 4 === $index ) {
				break;
			} else {
				$text .= $index;
			}
			$text .= '.';
		}
		return $text;
	}

	public static function inText(int $count): string {
		return '<' . ( 1 === $count ? 'one' : ( 2 === $count ? 'two' : 'more' ) ) . '>';
	}

	public static function kind(string $name): string {
		if ( '' === $name ) {
			return 'empty';
		} elseif ( '10' === $name ) {
			return 'ten ';
		} elseif ( 'page' === $name ) {
			return 'Page ';
		} elseif ( 'post' === $name ) {
			return 'Post ';
		}
		return 'other ';
	}

	public static function pair(int $count, string $name): string {
		if ( 0 === $count ) {
			return 'a' === $name ? 'both ' : 'zero ';
		} elseif ( 1 === $count ) {
			if ( 'a' === $name ) {
				return 'one ';
			} else {
				$rest = $name . $count;
				return $rest . ' ';
			}
		} else {
			$rest = $name . $count;
			return $rest . ' ';
		}
	}

	public static function raised(int $count): string {
		$previous_count = $count;
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		$subject = $previous_count;
		if ( 0 === $subject ) {
			return 'zero ' . $count . ' ';
		} elseif ( 1 === $subject ) {
			$count = \ReflaxePhpInt32Runtime::multiply( $count, 10 );
		} else {
			$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
			$subject_2 = $count;
			$count = 4 === $subject_2 ? 40 : $count;
		}
		return 'now ' . $count . ' ';
	}

	public static function size(int $count): string {
		if ( -7 === $count ) {
			return 'odd ';
		} elseif ( 0 === $count ) {
			return 'none ';
		} elseif ( 1 === $count || 2 === $count ) {
			return 'few ';
		} else {
			return 'many ';
		}
	}

	public static function statement(int $count): int {
		$value = 0;
		if ( 1 === $count ) {
			$value = 1;
			$value = \ReflaxePhpInt32Runtime::add( $value, 1 );
		} elseif ( 2 === $count ) {
			$value = \ReflaxePhpInt32Runtime::subtract( $value, 1 );
		}
		return $value;
	}
}
