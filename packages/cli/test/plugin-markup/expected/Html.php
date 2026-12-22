<?php

declare(strict_types=1);

namespace Typed\News\Markup;

class Hx_6_shared_4_Html {
	public static function characters(string $text): string {
		return (string) \Typed\News\Markup\ReflaxePhpStringRuntime::length( $text );
	}

	public static function next(int $value): string {
		return (string) self::successor( $value );
	}

	public static function successor(int $value): int {
		$value = \Typed\News\Markup\ReflaxePhpInt32Runtime::add( $value, 1 );
		return $value;
	}
}
