<?php

declare(strict_types=1);

class Hx_13_native_global_4_Main {
	public static function main(): void {
		\printf( "%s\n", 'typed-native-php' );
		echo (
			/* translators: %1$s: a tool name */
			\sprintf( '%1$s works', 'typed-native-php' )
		) . "\n";
		echo \sprintf(
			/* translators: %1$s: a tool name */
			'%1$s prints',
			\sprintf( '%1$s', 'typed-native-php' )
		) . "\n";
	}
}
