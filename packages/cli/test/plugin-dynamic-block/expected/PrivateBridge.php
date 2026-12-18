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
	 * Renders the block typed-cards/card with typed.cards.markup.CardView.render when its attributes match (string $title, int $count, bool $highlighted), its context matches (int postId, string postType, int queryId) and its inner content is a string; otherwise renders nothing.
	 *
	 * @param mixed $block_attributes Block attributes passed by WordPress.
	 * @param mixed $block_content The block's inner content, as WordPress rendered it.
	 * @param mixed $block_instance The WP_Block being rendered, which holds the block's context.
	 */
	public static function renderCard($block_attributes = null, $block_content = '', $block_instance = null): string {
		if ( \is_array( $block_attributes ) && \is_string( $block_content ) ) {
			$title = $block_attributes['title'] ?? 'Untitled';
			$count = $block_attributes['count'] ?? 3;
			$highlighted = $block_attributes['highlighted'] ?? false;
			$block_context = $block_instance instanceof \WP_Block ? $block_instance->context : array();
			$block_context = array(
				'postId'   => $block_context['postId'] ?? 0,
				'postType' => $block_context['postType'] ?? '',
				'queryId'  => $block_context['queryId'] ?? 0,
			);
			if ( \is_string( $title ) && \is_int( $count ) && $count >= -2147483648 && $count <= 2147483647 && \is_bool( $highlighted ) && \is_int( $block_context['postId'] ) && $block_context['postId'] >= -2147483648 && $block_context['postId'] <= 2147483647 && \is_string( $block_context['postType'] ) && \is_int( $block_context['queryId'] ) && $block_context['queryId'] >= -2147483648 && $block_context['queryId'] <= 2147483647 ) {
				return self::block_wrapper( \Typed\Cards\Markup\Hx_5_typed_5_cards_6_markup_8_CardView::render( array(
					'title'       => $title,
					'count'       => $count,
					'highlighted' => $highlighted,
				), $block_context, $block_content ), 'typed-cards/card' );
			}
		}
		\_doing_it_wrong( 'Typed\\Cards\\PrivateBridge::renderCard', 'Typed Cards (typed-cards): block typed-cards/card received attributes that do not match (string $title, int $count, bool $highlighted), or a context that does not match (int postId, string postType, int queryId), or inner content that is not a string; it rendered nothing.', '0.0.0' );
		return '';
	}

	/**
	 * Gives the root element of a block's server markup core's block wrapper attributes, merged with its own class, style, id and aria-label as get_block_wrapper_attributes() merges a render.php's.
	 *
	 * @param string $html The markup that the block's render function returned.
	 * @param string $block_name The block's name, for the report.
	 * @return string The markup with the wrapper attributes on its root element.
	 */
	private static function block_wrapper(string $html, string $block_name): string {
		if ( '' === $html ) {
			return $html;
		}
		if ( ! isset( \WP_Block_Supports::$block_to_render['blockName'] ) ) {
			return $html;
		}
		$root = new \WP_HTML_Tag_Processor( $html );
		if ( ! $root->next_tag() ) {
			\_doing_it_wrong( 'Typed\\Cards\\PrivateBridge::block_wrapper', 'Typed Cards (typed-cards): block ' . \esc_html( $block_name ) . ' rendered markup without a root element, so it has no block wrapper attributes; it was printed as it is.', '0.0.0' );
			return $html;
		}
		$extra = array();
		foreach ( array(
			'class',
			'style',
			'id',
			'aria-label',
		) as $name ) {
			$value = $root->get_attribute( $name );
			if ( \is_string( $value ) ) {
				$extra[ $name ] = $value;
			}
		}
		$wrapper = new \WP_HTML_Tag_Processor( '<div ' . \get_block_wrapper_attributes( $extra ) . '>' );
		if ( $wrapper->next_tag() ) {
			foreach ( (array) $wrapper->get_attribute_names_with_prefix( '' ) as $name ) {
				$value = $wrapper->get_attribute( $name );
				if ( \is_string( $value ) ) {
					$root->set_attribute( $name, $value );
				}
			}
		}
		return $root->get_updated_html();
	}

	public static function registerBlocks(): void {
		\register_block_type( __DIR__ . '/../blocks/card', array(
			'render_callback' => array( self::class, 'renderCard' ),
		) );
		\register_block_type( __DIR__ . '/../blocks/note' );
	}
}
