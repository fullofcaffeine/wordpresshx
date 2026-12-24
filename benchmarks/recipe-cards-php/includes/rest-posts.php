<?php
/**
 * REST routes under recipe-cards/v1 that read posts and the site name.
 *
 * @package RecipeCards
 */

namespace RecipeCards;

use WP_Error;
use WP_Post;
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
			'callback'            => __NAMESPACE__ . '\rest_post',
			'permission_callback' => '__return_true',
			'args'                => array(
				'id' => array( 'type' => 'integer' ),
			),
		)
	);
}

/**
 * GET /recipe-cards/v1/latest: the site title and the five newest published posts.
 *
 * @return WP_REST_Response
 */
function rest_latest_posts(): WP_REST_Response {
	return rest_ensure_response(
		array(
			'site'  => get_bloginfo( 'name' ),
			'posts' => array_map( __NAMESPACE__ . '\post_data', get_posts( array( 'numberposts' => 5 ) ) ),
		)
	);
}

/**
 * GET /recipe-cards/v1/drafts: the two newest drafts that the user may edit.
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
	return rest_ensure_response( array_map( __NAMESPACE__ . '\post_data', $drafts ) );
}

/**
 * GET /recipe-cards/v1/posts/<id>: a post or page that the user may read, or 404.
 *
 * Published posts are public, as in the core REST posts endpoint; other statuses need read_post. Attachments,
 * revisions, other post types, trashed posts and auto-drafts are never found.
 *
 * @param WP_REST_Request $request The request, with id already validated as an integer.
 * @return WP_REST_Response|WP_Error
 */
function rest_post( WP_REST_Request $request ) {
	$post  = get_post( $request['id'] );
	$found = $post
		&& in_array( $post->post_type, array( 'post', 'page' ), true )
		&& in_array( $post->post_status, array( 'publish', 'future', 'draft', 'pending', 'private' ), true )
		&& ( 'publish' === $post->post_status || current_user_can( 'read_post', $post->ID ) );
	if ( ! $found ) {
		return new WP_Error( 'rest_post_invalid_id', 'Invalid post ID.', array( 'status' => 404 ) );
	}
	return rest_ensure_response( post_data( $post ) );
}

/**
 * The fields a route answers for one post: its id, type, status, stored title and slug, its URL, its date in UTC, empty for a draft that has none yet, its author, parent and menu order, and its last change in UTC.
 *
 * @param WP_Post $post The post.
 * @return array<string, int|string>
 */
function post_data( WP_Post $post ): array {
	return array(
		'id'        => $post->ID,
		'type'      => $post->post_type,
		'status'    => $post->post_status,
		'title'     => $post->post_title,
		'slug'      => $post->post_name,
		'link'      => (string) get_permalink( $post ),
		'date'      => '0000-00-00 00:00:00' === $post->post_date_gmt ? '' : str_replace( ' ', 'T', $post->post_date_gmt ) . 'Z',
		'authorId'  => (int) $post->post_author,
		'parentId'  => $post->post_parent,
		'menuOrder' => $post->menu_order,
		'modified'  => get_gmt_from_date( $post->post_modified, 'Y-m-d\TH:i:s\Z' ),
	);
}
