<?php
/**
 * Plugin Name: Corner Shop
 * Description: The prices of a small shop. An example of a plugin in PHP and JavaScript with one part written in Haxe.
 * Version: 3.4.0
 * Requires at least: 7.0
 * Requires PHP: 7.4
 * License: GPL-2.0-or-later
 * Text Domain: corner-shop
 */

defined( 'ABSPATH' ) || exit;

const CORNER_SHOP_VERSION = '3.4.0';

/** The price of a product in cents, or null when the shop does not sell it. */
function corner_shop_price( string $product ): ?int {
	$prices = get_option( 'corner_shop_prices', array() );
	if ( ! isset( $prices[ $product ] ) ) {
		return null;
	}
	return (int) apply_filters( 'corner_shop_price', (int) $prices[ $product ], $product );
}

/** A price, as the shop writes it everywhere. */
function corner_shop_price_label( int $cents ): string {
	return number_format( $cents / 100, 2 ) . ' EUR';
}

// [shop_price product="bread"]
add_shortcode( 'shop_price', static function ( $attributes ): string {
	$cents = corner_shop_price( (string) ( $attributes['product'] ?? '' ) );
	return null === $cents ? '' : esc_html( corner_shop_price_label( $cents ) );
} );

add_action( 'enqueue_block_editor_assets', static function (): void {
	wp_enqueue_script( 'corner-shop-editor', plugins_url( 'assets/editor.js', __FILE__ ), array( 'wp-blocks' ), CORNER_SHOP_VERSION, true );
} );

register_activation_hook( __FILE__, static function (): void {
	add_option( 'corner_shop_prices', array( 'bread' => 450, 'cake' => 2400 ) );
} );

/*
 * The weekly offers, written in Haxe: ../package.sh builds the folder includes/offers/ from ../haxe. It is a complete
 * plugin, with a header of its own. It is two folders down, where WordPress does not look for the main file of a plugin.
 *
 * WordPress tells only this file that the plugin is activated, and tells no plugin that it is updated. So the first
 * request after either of them starts the part as an activation does: it adds the addresses of the offers. A site
 * without mbstring or UTF-8 cannot run the part, which then has no post type, and tells the administrators why.
 */
require_once __DIR__ . '/includes/offers/corner-shop.php';
add_action( 'init', static function (): void {
	if ( CORNER_SHOP_VERSION !== get_option( 'corner_shop_version' ) && post_type_exists( 'corner_shop_offer' ) ) {
		update_option( 'corner_shop_version', CORNER_SHOP_VERSION );
		do_action( 'activate_' . plugin_basename( __DIR__ . '/includes/offers/corner-shop.php' ), false );
	}
}, 99 );
register_deactivation_hook( __FILE__, static function ( $network_wide ): void {
	delete_option( 'corner_shop_version' );
	do_action( 'deactivate_' . plugin_basename( __DIR__ . '/includes/offers/corner-shop.php' ), $network_wide );
} );
