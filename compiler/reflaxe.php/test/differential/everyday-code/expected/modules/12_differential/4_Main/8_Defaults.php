<?php

declare(strict_types=1);

class Hx_12_differential_8_Defaults {
	public static function first(int $size, string $name): string {
		return $name . $size;
	}

	public static function isLong(int $length, int $limit = 10): bool {
		return $length > $limit;
	}

	public static function label(string $text, int $page = -1, bool $brackets = true, string $end = '.'): string {
		return ( $brackets ? '[' : '' ) . $text . ' ' . $page . ( $brackets ? ']' : '' ) . $end;
	}

	public static function next(int $count, int $step = 1): int {
		return \ReflaxePhpInt32Runtime::add( $count, $step );
	}
}
