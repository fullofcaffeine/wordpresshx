<?php
defined( 'WP_UNINSTALL_PLUGIN' ) || exit;

delete_option( 'corner_shop_prices' );

// What the part written in Haxe stored.
require __DIR__ . '/offers/uninstall.php';
