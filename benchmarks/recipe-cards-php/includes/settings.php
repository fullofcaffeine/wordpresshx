<?php
/**
 * Settings > Recipe Cards: a Settings API page with the card footer and the cooking-time switch.
 *
 * @package RecipeCards
 */

namespace RecipeCards;

defined( 'ABSPATH' ) || exit;

const SETTINGS_PAGE = 'recipe-cards';

add_action( 'admin_init', __NAMESPACE__ . '\register_settings' );
add_action( 'admin_menu', __NAMESPACE__ . '\add_settings_page' );

/**
 * Registers both options with their sanitizers, and the fields that edit them.
 *
 * options.php checks the page's nonce and the manage_options capability before it saves.
 */
function register_settings(): void {
	register_setting(
		SETTINGS_PAGE,
		'recipe_cards_footer',
		array(
			'type'              => 'string',
			'default'           => 'Cooked with Recipe Cards',
			'sanitize_callback' => __NAMESPACE__ . '\sanitize_footer',
		)
	);
	register_setting(
		SETTINGS_PAGE,
		'recipe_cards_show_time',
		array(
			'type'              => 'boolean',
			'default'           => true,
			'sanitize_callback' => 'rest_sanitize_boolean',
		)
	);

	add_settings_section( 'recipe_cards_card', '', '__return_false', SETTINGS_PAGE );
	add_settings_field(
		'recipe_cards_footer',
		esc_html__( 'Card footer', 'recipe-cards' ),
		__NAMESPACE__ . '\render_footer_field',
		SETTINGS_PAGE,
		'recipe_cards_card',
		array( 'label_for' => 'recipe_cards_footer' )
	);
	add_settings_field(
		'recipe_cards_show_time',
		esc_html__( 'Show cooking time', 'recipe-cards' ),
		__NAMESPACE__ . '\render_show_time_field',
		SETTINGS_PAGE,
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
function sanitize_footer( $value ): string {
	return trim( mb_substr( sanitize_text_field( (string) $value ), 0, 60 ) );
}

/**
 * Adds Settings > Recipe Cards for administrators.
 */
function add_settings_page(): void {
	add_options_page( __( 'Recipe Cards', 'recipe-cards' ), esc_html__( 'Recipe Cards', 'recipe-cards' ), 'manage_options', SETTINGS_PAGE, __NAMESPACE__ . '\render_settings_page' );
}

/**
 * Prints the text field for the footer.
 */
function render_footer_field(): void {
	printf(
		'<input type="text" id="recipe_cards_footer" name="recipe_cards_footer" value="%s" class="regular-text">',
		esc_attr( get_option( 'recipe_cards_footer' ) )
	);
}

/**
 * Prints the checkbox for the cooking-time switch.
 */
function render_show_time_field(): void {
	printf(
		'<input type="checkbox" id="recipe_cards_show_time" name="recipe_cards_show_time" value="1"%s>',
		get_option( 'recipe_cards_show_time' ) ? ' checked' : ''
	);
}

/**
 * Prints the page: the heading, an intro with the saved values, and the Settings API form.
 */
function render_settings_page(): void {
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
	settings_fields( SETTINGS_PAGE );
	do_settings_sections( SETTINGS_PAGE );
	submit_button();
	echo '</form></div>';
}
