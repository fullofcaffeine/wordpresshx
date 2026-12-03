<?php

declare(strict_types=1);

namespace Acme\First;

class Hx_7_library_6_Labels {
	public static function badge(string $label, int $count): string {
		return '[' . $label . ': ' . (string) \Acme\First\Hx_7_library_7_Counter::next( $count ) . ']';
	}

	public static function measured(string $label): string {
		return $label . ' has ' . (string) \Acme\First\ReflaxePhpStringRuntime::length( $label ) . ' characters';
	}
}
