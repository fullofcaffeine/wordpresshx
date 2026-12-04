<?php
/**
 * REST API routes under recipe-cards/v1.
 *
 * @package RecipeCards
 */

namespace RecipeCards;

use WP_REST_Request;
use WP_REST_Response;
use WP_REST_Server;

defined( 'ABSPATH' ) || exit;

const GRAMS_PER_OUNCE = 28.349523125;

add_action( 'rest_api_init', __NAMESPACE__ . '\register_rest_routes' );

/**
 * Registers the public convert and card routes and the editors-only kitchen route.
 */
function register_rest_routes(): void {
	register_rest_route(
		'recipe-cards/v1',
		'/convert/(?P<grams>\d+)',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => __NAMESPACE__ . '\rest_convert',
			'permission_callback' => '__return_true',
			'args'                => array(
				// The schema validates and casts the path value; keep it in the 32-bit integer range.
				'grams' => array(
					'type'     => 'integer',
					'required' => true,
					'minimum'  => -2147483648,
					'maximum'  => 2147483647,
				),
			),
		)
	);

	register_rest_route(
		'recipe-cards/v1',
		'/card',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => __NAMESPACE__ . '\rest_card',
			'permission_callback' => '__return_true',
		)
	);

	register_rest_route(
		'recipe-cards/v1',
		'/kitchen',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => __NAMESPACE__ . '\rest_kitchen_status',
			'permission_callback' => static function () {
				return current_user_can( 'edit_posts' );
			},
		)
	);
}

/**
 * GET /recipe-cards/v1/convert/<grams>: the weight in grams and in whole ounces.
 *
 * @param WP_REST_Request $request The request, with grams already validated as an integer.
 * @return WP_REST_Response
 */
function rest_convert( WP_REST_Request $request ): WP_REST_Response {
	$grams = $request['grams'];
	return rest_ensure_response(
		array(
			'grams'  => $grams,
			'ounces' => (int) round( $grams / GRAMS_PER_OUNCE ),
		)
	);
}

/**
 * GET /recipe-cards/v1/kitchen: whether the init action has opened the kitchen in this request.
 *
 * @return WP_REST_Response
 */
function rest_kitchen_status(): WP_REST_Response {
	return rest_ensure_response( array( 'open' => ! empty( $GLOBALS['recipe_cards_kitchen_open'] ) ) );
}

/**
 * GET /recipe-cards/v1/card: the card footer and whether cards show the cooking time.
 *
 * @return WP_REST_Response
 */
function rest_card(): WP_REST_Response {
	return rest_ensure_response(
		array(
			'footer'   => (string) get_option( 'recipe_cards_footer', 'Cooked with Recipe Cards' ),
			'showTime' => (bool) get_option( 'recipe_cards_show_time', true ),
		)
	);
}
