<?php

declare(strict_types=1);

class Hx_12_differential_8_Counting {
	public static function added(int $total, int $step): int {
		$total = \ReflaxePhpInt32Runtime::add( $total, $step );
		return $total;
	}

	public static function down(int $count): int {
		$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		return $count;
	}

	public static function inArgument(int $count): string {
		$result = 0;
		$result = \ReflaxePhpInt32Runtime::add( Hx_12_differential_5_Steps::say( 1 ), \ReflaxePhpInt32Runtime::multiply( Hx_12_differential_5_Steps::say( $count ), Hx_12_differential_5_Steps::say( 2 ) ) );
		$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		return $result . '/' . $count;
	}

	public static function inCondition(int $count): string {
		$previous_count = $count;
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		if ( $previous_count > 3 ) {
			return 'over ' . $count;
		}
		$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		if ( 3 === $count ) {
			return 'three ' . $count;
		}
		return 'other ' . $count;
	}

	public static function inText(int $count): string {
		$text = 'a' . $count . 'b';
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		$text .= $count;
		return $text . '/' . $count;
	}

	public static function listItem(int $first): int {
		$values = array(
			$first,
			2147483647,
		);
		$values[0] = \ReflaxePhpInt32Runtime::add( $values[0], 10 );
		$values[0] = \ReflaxePhpInt32Runtime::subtract( $values[0], 1 );
		$values[1] = \ReflaxePhpInt32Runtime::add( $values[1], 1 );
		return \ReflaxePhpInt32Runtime::add( $values[0], $values[1] );
	}

	public static function multiplied(int $total, int $factor): int {
		$total = \ReflaxePhpInt32Runtime::multiply( $total, $factor );
		return $total;
	}

	public static function ownValue(int $total): int {
		$total = \ReflaxePhpInt32Runtime::add( $total, \ReflaxePhpInt32Runtime::add( $total, 1 ) );
		$total = \ReflaxePhpInt32Runtime::subtract( $total, \ReflaxePhpInt32Runtime::subtract( $total, 3 ) );
		$total = \ReflaxePhpInt32Runtime::multiply( $total, \ReflaxePhpInt32Runtime::subtract( $total, 1 ) );
		return $total;
	}

	public static function postfix(int $count): string {
		$before = $count;
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		return $before . '/' . $count;
	}

	public static function prefix(int $count): string {
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		$after = $count;
		return $after . '/' . $count;
	}

	public static function remainder(int $total): int {
		$total = $total % 5;
		return $total;
	}

	public static function returnedPostfix(int $count): int {
		return $count;
	}

	public static function returnedPostfixDown(int $count): int {
		return $count;
	}

	public static function returnedPrefix(int $count): int {
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		return $count;
	}

	public static function returnedPrefixDown(int $count): int {
		$count = \ReflaxePhpInt32Runtime::subtract( $count, 1 );
		return $count;
	}

	public static function subtracted(int $total, int $step): int {
		$total = \ReflaxePhpInt32Runtime::subtract( $total, \ReflaxePhpInt32Runtime::subtract( $step, 0 ) );
		return $total;
	}

	public static function up(int $count): int {
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		return $count;
	}

	public static function withCall(int $total): int {
		$total = \ReflaxePhpInt32Runtime::add( $total, \ReflaxePhpInt32Runtime::subtract( Hx_12_differential_5_Steps::say( 3 ), Hx_12_differential_5_Steps::say( 4 ) ) );
		$total = \ReflaxePhpInt32Runtime::multiply( $total, Hx_12_differential_5_Steps::say( $total ) );
		return $total;
	}
}
