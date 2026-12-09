<?php

declare(strict_types=1);

namespace Todo\Readiness;

class PrivateBridge {
	/**
	 * Loads the plugin's editor extensions script, with its translations, in every block editor except the widgets editors.
	 */
	public static function enqueueEditorExtensions(): void {
		if ( \wp_script_is( 'wp-edit-widgets', 'enqueued' ) || \wp_script_is( 'wp-customize-widgets', 'enqueued' ) ) {
			return;
		}
		$asset = require __DIR__ . '/../editor/extensions.asset.php';
		\wp_enqueue_script( 'wphx-todo-readiness-editor-extensions', \plugins_url( 'editor/extensions.js', \dirname( __DIR__ ) . '/todo-readiness.php' ), $asset['dependencies'], $asset['version'], array(
			'in_footer' => true,
		) );
		if ( \in_array( 'wp-i18n', $asset['dependencies'], true ) ) {
			\wp_set_script_translations( 'wphx-todo-readiness-editor-extensions', 'todo-readiness' );
		}
	}
}
