<?php
/**
 * Plugin Name:       Recipe Cards
 * Description:       A recipe card block, a grams-to-ounces REST route and a card settings page for a food blog.
 * Version:           0.1.0
 * Requires at least: 7.0
 * Requires PHP:      7.4
 *
 * @package RecipeCards
 */

defined( 'ABSPATH' ) || exit;

/*
 * The init action and the the_title filter.
 */

add_action( 'init', 'recipe_cards_open_kitchen' );
add_filter( 'the_title', 'recipe_cards_label_recipe_title' );

/**
 * Marks the kitchen open for the rest of this request. The kitchen REST route reports it.
 */
function recipe_cards_open_kitchen(): void {
	$GLOBALS['recipe_cards_kitchen_open'] = true;
}

/**
 * Shows a title such as "Recipe: Lemon pancakes" as "Lemon pancakes (recipe)". Other titles do not change.
 *
 * @param string $title The post title.
 * @return string
 */
function recipe_cards_label_recipe_title( $title ) {
	$prefix = 'Recipe: ';
	if ( ! str_starts_with( $title, $prefix ) ) {
		return $title;
	}
	/* translators: %1$s: the dish, the title without its "Recipe: " prefix */
	return sprintf( _x( '%1$s (recipe)', 'post title', 'recipe-cards' ), substr( $title, strlen( $prefix ) ) );
}

/*
 * REST API routes under recipe-cards/v1.
 */

const RECIPE_CARDS_GRAMS_PER_OUNCE = 28.349523125;

add_action( 'rest_api_init', 'recipe_cards_register_rest_routes' );

/**
 * Registers the public convert and card routes and the editors-only kitchen route.
 */
function recipe_cards_register_rest_routes(): void {
	register_rest_route(
		'recipe-cards/v1',
		'/convert/(?P<grams>\d+)',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => 'recipe_cards_rest_convert',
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
			'callback'            => 'recipe_cards_rest_card',
			'permission_callback' => '__return_true',
		)
	);

	register_rest_route(
		'recipe-cards/v1',
		'/kitchen',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => 'recipe_cards_rest_kitchen_status',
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
function recipe_cards_rest_convert( WP_REST_Request $request ): WP_REST_Response {
	$grams = $request['grams'];
	return rest_ensure_response(
		array(
			'grams'  => $grams,
			'ounces' => (int) round( $grams / RECIPE_CARDS_GRAMS_PER_OUNCE ),
		)
	);
}

/**
 * GET /recipe-cards/v1/kitchen: whether the init action has opened the kitchen in this request.
 *
 * @return WP_REST_Response
 */
function recipe_cards_rest_kitchen_status(): WP_REST_Response {
	return rest_ensure_response( array( 'open' => ! empty( $GLOBALS['recipe_cards_kitchen_open'] ) ) );
}

/**
 * GET /recipe-cards/v1/card: the card footer and whether cards show the cooking time.
 *
 * @return WP_REST_Response
 */
function recipe_cards_rest_card(): WP_REST_Response {
	return rest_ensure_response(
		array(
			'footer'   => (string) get_option( 'recipe_cards_footer', 'Cooked with Recipe Cards' ),
			'showTime' => (bool) get_option( 'recipe_cards_show_time', true ),
		)
	);
}

/*
 * REST routes under recipe-cards/v1 that read posts and the site name.
 */

add_action( 'rest_api_init', 'recipe_cards_register_post_routes' );

/**
 * Registers the public latest and posts/<id> routes and the editors-only drafts route.
 */
function recipe_cards_register_post_routes(): void {
	register_rest_route(
		'recipe-cards/v1',
		'/latest',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => 'recipe_cards_rest_latest_posts',
			'permission_callback' => '__return_true',
		)
	);

	register_rest_route(
		'recipe-cards/v1',
		'/drafts',
		array(
			'methods'             => WP_REST_Server::READABLE,
			'callback'            => 'recipe_cards_rest_drafts',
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
			'callback'            => 'recipe_cards_rest_post',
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
function recipe_cards_rest_latest_posts(): WP_REST_Response {
	return rest_ensure_response(
		array(
			'site'  => get_bloginfo( 'name' ),
			'posts' => array_map( 'recipe_cards_post_data', get_posts( array( 'numberposts' => 5 ) ) ),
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
function recipe_cards_rest_drafts(): WP_REST_Response {
	$drafts = get_posts(
		array(
			'post_status' => 'draft',
			'numberposts' => 2,
			'perm'        => 'editable',
		)
	);
	return rest_ensure_response( array_map( 'recipe_cards_post_data', $drafts ) );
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
function recipe_cards_rest_post( WP_REST_Request $request ) {
	$post  = get_post( $request['id'] );
	$found = $post
		&& in_array( $post->post_type, array( 'post', 'page' ), true )
		&& in_array( $post->post_status, array( 'publish', 'future', 'draft', 'pending', 'private' ), true )
		&& ( 'publish' === $post->post_status || current_user_can( 'read_post', $post->ID ) );
	if ( ! $found ) {
		return new WP_Error( 'rest_post_invalid_id', 'Invalid post ID.', array( 'status' => 404 ) );
	}
	return rest_ensure_response( recipe_cards_post_data( $post ) );
}

/**
 * The fields a route answers for one post: its id, type, status, stored title and slug, its URL, its date in UTC, empty for a draft that has none yet, its author, parent and menu order, and its last change in UTC.
 *
 * @param WP_Post $post The post.
 * @return array<string, int|string>
 */
function recipe_cards_post_data( WP_Post $post ): array {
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

/*
 * The Recipe card and Latest recipes blocks.
 */

add_action( 'init', 'recipe_cards_register_blocks' );

/**
 * Registers each block from its built block.json, which names its editor script and render.php.
 */
function recipe_cards_register_blocks(): void {
	register_block_type( __DIR__ . '/build/recipe' );
	register_block_type( __DIR__ . '/build/latest-recipes' );
}

/*
 * Settings > Recipe Cards: a Settings API page with the card footer and the cooking-time switch.
 */

const RECIPE_CARDS_SETTINGS_PAGE = 'recipe-cards';

add_action( 'admin_init', 'recipe_cards_register_settings' );
add_action( 'admin_menu', 'recipe_cards_add_settings_page' );

/**
 * Registers both options with their sanitizers, and the fields that edit them.
 *
 * options.php checks the page's nonce and the manage_options capability before it saves.
 */
function recipe_cards_register_settings(): void {
	register_setting(
		RECIPE_CARDS_SETTINGS_PAGE,
		'recipe_cards_footer',
		array(
			'type'              => 'string',
			'default'           => 'Cooked with Recipe Cards',
			'sanitize_callback' => 'recipe_cards_sanitize_footer',
		)
	);
	register_setting(
		RECIPE_CARDS_SETTINGS_PAGE,
		'recipe_cards_show_time',
		array(
			'type'              => 'boolean',
			'default'           => true,
			'sanitize_callback' => 'rest_sanitize_boolean',
		)
	);

	add_settings_section( 'recipe_cards_card', '', '__return_false', RECIPE_CARDS_SETTINGS_PAGE );
	add_settings_field(
		'recipe_cards_footer',
		esc_html__( 'Card footer', 'recipe-cards' ),
		'recipe_cards_render_footer_field',
		RECIPE_CARDS_SETTINGS_PAGE,
		'recipe_cards_card',
		array( 'label_for' => 'recipe_cards_footer' )
	);
	add_settings_field(
		'recipe_cards_show_time',
		esc_html__( 'Show cooking time', 'recipe-cards' ),
		'recipe_cards_render_show_time_field',
		RECIPE_CARDS_SETTINGS_PAGE,
		'recipe_cards_card',
		array( 'label_for' => 'recipe_cards_show_time' )
	);
}

/**
 * Keeps the footer to one line of plain text of at most 60 characters.
 *
 * @param mixed $value The submitted value.
 * @return string
 */
function recipe_cards_sanitize_footer( $value ): string {
	return trim( mb_substr( sanitize_text_field( (string) $value ), 0, 60 ) );
}

/**
 * Adds Settings > Recipe Cards for administrators.
 */
function recipe_cards_add_settings_page(): void {
	add_options_page( __( 'Recipe Cards', 'recipe-cards' ), esc_html__( 'Recipe Cards', 'recipe-cards' ), 'manage_options', RECIPE_CARDS_SETTINGS_PAGE, 'recipe_cards_render_settings_page' );
}

/**
 * Prints the text field for the footer.
 */
function recipe_cards_render_footer_field(): void {
	printf(
		'<input type="text" id="recipe_cards_footer" name="recipe_cards_footer" value="%s" class="regular-text">',
		esc_attr( get_option( 'recipe_cards_footer' ) )
	);
}

/**
 * Prints the checkbox for the cooking-time switch.
 */
function recipe_cards_render_show_time_field(): void {
	printf(
		'<input type="checkbox" id="recipe_cards_show_time" name="recipe_cards_show_time" value="1"%s>',
		get_option( 'recipe_cards_show_time' ) ? ' checked' : ''
	);
}

/**
 * Prints the page: the heading, an intro with the saved values, and the Settings API form.
 */
function recipe_cards_render_settings_page(): void {
	if ( ! current_user_can( 'manage_options' ) ) {
		return;
	}

	echo '<div class="wrap"><h1>' . esc_html( get_admin_page_title() ) . '</h1>';
	printf(
		'<div class="recipe-cards-intro"><p>%1$s <strong>%2$s</strong></p><p>%3$s <strong>%4$s</strong></p></div>',
		esc_html__( 'Card footer:', 'recipe-cards' ),
		esc_html( get_option( 'recipe_cards_footer' ) ),
		esc_html__( 'Show cooking time:', 'recipe-cards' ),
		get_option( 'recipe_cards_show_time' )
			/* translators: whether cards show the cooking time */
			? esc_html__( 'yes', 'recipe-cards' )
			: esc_html__( 'no', 'recipe-cards' )
	);
	echo '<form action="options.php" method="post">';
	settings_fields( RECIPE_CARDS_SETTINGS_PAGE );
	do_settings_sections( RECIPE_CARDS_SETTINGS_PAGE );
	submit_button();
	echo '</form></div>';
}
