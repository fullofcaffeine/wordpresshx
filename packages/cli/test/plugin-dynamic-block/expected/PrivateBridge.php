<?php

declare(strict_types=1);

namespace Typed\Cards;

class PrivateBridge {
	/**
	 * Loads the plugin's editor extensions script, with its translations, in every block editor except the widgets editors.
	 */
	public static function enqueueEditorExtensions(): void {
		if ( \wp_script_is( 'wp-edit-widgets', 'enqueued' ) || \wp_script_is( 'wp-customize-widgets', 'enqueued' ) ) {
			return;
		}
		$asset = require __DIR__ . '/../editor/extensions.asset.php';
		\wp_enqueue_script( 'wphx-typed-cards-editor-extensions', \plugins_url( 'editor/extensions.js', \dirname( __DIR__ ) . '/typed-cards.php' ), $asset['dependencies'], $asset['version'], array(
			'in_footer' => true,
		) );
		if ( \in_array( 'wp-i18n', $asset['dependencies'], true ) ) {
			\wp_set_script_translations( 'wphx-typed-cards-editor-extensions', 'typed-cards' );
		}
	}

	/**
	 * Renders the block typed-cards/card with typed.cards.markup.CardView.render when its attributes match (string $title, int $count, bool $highlighted); otherwise renders nothing.
	 *
	 * @param mixed $block_attributes Block attributes passed by WordPress.
	 */
	public static function renderCard($block_attributes = null): string {
		if ( \is_array( $block_attributes ) ) {
			$title = $block_attributes['title'] ?? 'Untitled';
			$count = $block_attributes['count'] ?? 3;
			$highlighted = $block_attributes['highlighted'] ?? false;
			if ( \is_string( $title ) && \is_int( $count ) && $count >= -2147483648 && $count <= 2147483647 && \is_bool( $highlighted ) ) {
				return \Typed\Cards\Markup\Hx_5_typed_5_cards_6_markup_8_CardView::render( array(
					'title'       => $title,
					'count'       => $count,
					'highlighted' => $highlighted,
				) );
			}
		}
		\_doing_it_wrong( 'Typed\\Cards\\PrivateBridge::renderCard', 'Typed Cards (typed-cards): block typed-cards/card received attributes that do not match (string $title, int $count, bool $highlighted); it rendered nothing.', '0.0.0' );
		return '';
	}

	public static function registerBlocks(): void {
		\register_block_type( __DIR__ . '/../blocks/card', array(
			'render_callback' => array( self::class, 'renderCard' ),
		) );
		\register_block_type( __DIR__ . '/../blocks/note' );
	}
}
