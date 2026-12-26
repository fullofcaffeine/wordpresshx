<?php
defined( 'WP_UNINSTALL_PLUGIN' ) || exit;

delete_option( 'corner_shop_prices' );
delete_option( 'corner_shop_version' );

// What the part written in Haxe stored.
require __DIR__ . '/includes/offers/uninstall.php';
