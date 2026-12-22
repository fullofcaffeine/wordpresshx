<?php

declare(strict_types=1);

class Hx_12_differential_7_Calling {
	public static function asked(int $count): string {
		return ( Hx_12_differential_10_Signatures::fits( $count, 'abc' ) && Hx_12_differential_10_Signatures::isPage( 'page', Hx_12_differential_5_Steps::say( $count ) === 3, 0 ) ) ? 'yes' : 'no';
	}

	public static function both(int $first, bool $fits, int $last): void {
		$unused = Hx_12_differential_5_Steps::say( $fits ? \ReflaxePhpInt32Runtime::multiply( $first, 10 ) : \ReflaxePhpInt32Runtime::multiply( $last, 10 ) );
	}

	public static function branches(int $count, bool $open): void {
		if ( $open ) {
			self::nothing();
			$unused = Hx_12_differential_5_Steps::say( 20 );
		} else {
			$unused = Hx_12_differential_5_Steps::say( 21 );
		}
		if ( 1 === $count ) {
			$unused = Hx_12_differential_5_Steps::say( 22 );
		} else {
			self::early( 23, '' );
		}
		if ( $open ) {
			$unused = Hx_12_differential_5_Steps::say( 24 );
		} else {
			$unused = self::unchanged( 25 );
		}
	}

	public static function counted(int $count): int {
		$unused = Hx_12_differential_5_Steps::say( $count );
		$count = \ReflaxePhpInt32Runtime::add( $count, 1 );
		$unused = Hx_12_differential_5_Steps::say( $count );
		return $count;
	}

	public static function early(int $count, string $name): void {
		if ( 0 === $count ) {
			return;
		}
		$unused = Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::add( $count, \ReflaxePhpStringRuntime::length( $name ) ) );
	}

	public static function nothing(): void {
	}

	public static function ordered(int $count, string $name, bool $open): void {
		self::both( Hx_12_differential_5_Steps::say( $count ), Hx_12_differential_10_Signatures::fits( Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::add( $count, 1 ) ), $name ), Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::add( $count, 2 ) ) );
		$unused = Hx_12_differential_5_Steps::say( \ReflaxePhpInt32Runtime::add( $count, 3 ) );
	}

	public static function passed(int $count): string {
		$wide = Hx_12_differential_10_Signatures::fits( $count, 'four' );
		return Hx_12_differential_8_Defaults::label( Hx_12_differential_10_Signatures::name(), Hx_12_differential_10_Signatures::width( $count, $wide ), Hx_12_differential_10_Signatures::isOpen(), Hx_12_differential_10_Signatures::word( $wide ) );
	}

	public static function repeated(int $count): void {
		for ( $index = 0; $index < $count; ++$index ) {
			self::early( $index, 'ab' );
		}
	}

	public static function say(string $text, int $times): void {
		self::repeated( \ReflaxePhpStringRuntime::length( $text ) > 3 ? \ReflaxePhpInt32Runtime::add( $times, 1 ) : $times );
	}

	public static function shouted(string $text): string {
		self::say( $text, 1 );
		return $text . '!';
	}

	public static function unchanged(int $count): int {
		return $count;
	}
}
