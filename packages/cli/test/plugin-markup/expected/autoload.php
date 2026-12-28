<?php

declare(strict_types=1);

if ( ! defined( 'ABSPATH' ) ) {
	return;
}
spl_autoload_register( static function (string $class_name): void {
	$class_files = array(
		'Typed\\News\\Markup\\ReflaxePhpInt32Runtime'  => __DIR__ . '/markup/runtime/ReflaxePhpInt32Runtime.php',
		'Typed\\News\\Markup\\ReflaxePhpStringRuntime' => __DIR__ . '/markup/runtime/ReflaxePhpStringRuntime.php',
		'Typed\\News\\Markup\\Hx_6_shared_4_Html'      => __DIR__ . '/markup/modules/6_shared/4_Html/4_Html.php',
		'Typed\\News\\Markup\\Hx_5_typed_4_news_6_markup_10_TitleBadge' => __DIR__ . '/markup/modules/5_typed/4_news/6_markup/10_TitleBadge/10_TitleBadge.php',
	);
	if ( isset( $class_files[ $class_name ] ) ) {
		require_once $class_files[ $class_name ];
	}
} );
require_once __DIR__ . '/Bootstrap.php';
require_once __DIR__ . '/PrivateBridge.php';
require_once __DIR__ . '/register-adapters.php';
