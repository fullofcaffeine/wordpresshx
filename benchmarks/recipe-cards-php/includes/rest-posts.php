<?php
/**
 * REST routes under recipe-cards/v1 that read posts and the site name.
 *
 * @package RecipeCards
 */

namespace RecipeCards;

use WP_REST_Request;
use WP_REST_Response;
use WP_REST_Server;

defined( 'ABSPATH' ) || exit;

add_action( 'rest_api_init', __NAMESPACE__ . '\register_post_routes' );

/**
 * Registers the public latest and posts/<id> routes and the editors-only drafts route.
 */
function register_post_routes(): void {
	register_rest_route(
		'recipe-cards/v1',
		'/latest',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => __NAMESPACE__ . '\rest_latest_posts',
			'permission_callback' => '__return_true',
		)
	);

	register_rest_route(
		'recipe-cards/v1',
		'/drafts',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => __NAMESPACE__ . '\rest_drafts',
			'permission_callback' => static function () {
				return current_user_can( 'edit_posts' );
			},
		)
	);

	register_rest_route(
		'recipe-cards/v1',
		'/posts/(?P<id>\d+)',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => __NAMESPACE__ . '\rest_post_summary',
			'permission_callback' => '__return_true',
			'args'                => array(
				'id' => array( 'type' => 'integer' ),
			),
		)
	);
}

/**
 * GET /recipe-cards/v1/latest: the site title, and the five newest published posts' count and newest and oldest stored titles.
 *
 * @return WP_REST_Response
 */
function rest_latest_posts(): WP_REST_Response {
	$posts = get_posts( array( 'numberposts' => 5 ) );
	return rest_ensure_response(
		array(
			'site'   => get_bloginfo( 'name' ),
			'count'  => count( $posts ),
			'newest' => $posts ? $posts[0]->post_title : '',
			'oldest' => $posts ? end( $posts )->post_title : '',
		)
	);
}

/**
 * GET /recipe-cards/v1/drafts: how many of the two newest drafts the user may edit it found, and the newest one's stored title.
 *
 * With perm=editable, WP_Query keeps other authors' drafts only for users who can edit others' posts.
 *
 * @return WP_REST_Response
 */
function rest_drafts(): WP_REST_Response {
	$drafts = get_posts(
		array(
			'post_status' => 'draft',
			'numberposts' => 2,
			'perm'        => 'editable',
		)
	);
	return rest_ensure_response(
		array(
			'count'  => count( $drafts ),
			'newest' => $drafts ? $drafts[0]->post_title : '',
		)
	);
}

/**
 * GET /recipe-cards/v1/posts/<id>: the type, status and stored title of a post or page that the user may read.
 *
 * Published posts are public, as in the core REST posts endpoint; other statuses need read_post. Attachments,
 * revisions, other post types, trashed posts and auto-drafts are never found.
 *
 * @param WP_REST_Request $request The request, with id already validated as an integer.
 * @return WP_REST_Response
 */
function rest_post_summary( WP_REST_Request $request ): WP_REST_Response {
	$post  = get_post( $request['id'] );
	$found = $post
		&& in_array( $post->post_type, array( 'post', 'page' ), true )
		&& in_array( $post->post_status, array( 'publish', 'future', 'draft', 'pending', 'private' ), true )
		&& ( 'publish' === $post->post_status || current_user_can( 'read_post', $post->ID ) );
	return rest_ensure_response(
		array(
			'found'  => $found,
			'type'   => $found ? $post->post_type : '',
			'status' => $found ? $post->post_status : '',
			'title'  => $found ? $post->post_title : '',
		)
	);
}
