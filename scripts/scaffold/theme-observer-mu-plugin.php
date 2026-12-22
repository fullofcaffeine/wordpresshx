<?php
/**
 * A must-use plugin of scripts/scaffold/test-theme.py that observes, and does
 * not change, how WordPress renders a page:
 *
 * - the X-WordPressHx-Template header names the file that the template
 *   hierarchy chose, read at the last priority of template_include and
 *   returned unchanged;
 * - an HTML comment after the page counts the the_content filter runs and
 *   lists every _doing_it_wrong(), deprecation and PHP warning or notice.
 *
 * It registers one public post type of its own, wphx_book, so that the test
 * can read a single post of a type that is not `post`.
 *
 * Some hooks act only when the request asks for them, for the theme test's
 * own cases: ?wphx_link=js|relative|quote|entity makes post_link return a
 * javascript: URL, a protocol-relative //host URL, /"/host (esc_url deletes
 * the quote) or /&#47;host (the browser decodes the reference to /),
 * ?wphx_home=js makes home_url('/') return a javascript: URL,
 * ?wphx_loop_start=1 makes loop_start, loop_end and loop_no_results print
 * marker comments, and ?wphx_translate_early=1 translates a text of the
 * theme's domain at once, before after_setup_theme, so that the test sees
 * this observer record WordPress 7.0's report of a translation loaded too
 * early.
 *
 * @package wordpresshx
 */

add_action(
	'init',
	static function () {
		register_post_type(
			'wphx_book',
			array(
				'label'  => 'Books',
				'public' => true,
			)
		);
	}
);

// Avatars from the site itself instead of Gravatar, so that no page needs the network.
add_filter(
	'get_avatar_url',
	static function () {
		return includes_url( 'images/blank.gif' );
	}
);

$GLOBALS['wphx_observed'] = array(
	'content' => 0,
	'notices' => array(),
);

add_filter(
	'template_include',
	static function ( $template ) {
		if ( ! headers_sent() ) {
			header( 'X-WordPressHx-Template: ' . basename( (string) $template ) );
		}
		return $template;
	},
	PHP_INT_MAX
);

add_filter(
	'the_content',
	static function ( $content ) {
		++$GLOBALS['wphx_observed']['content'];
		return $content;
	},
	0
);

foreach ( array( 'doing_it_wrong_run', 'deprecated_function_run', 'deprecated_file_included', 'deprecated_argument_run', 'deprecated_hook_run' ) as $wphx_hook ) {
	add_action(
		$wphx_hook,
		static function ( $subject = '' ) use ( $wphx_hook ) {
			$GLOBALS['wphx_observed']['notices'][] = $wphx_hook . ': ' . ( is_string( $subject ) ? $subject : '' );
		}
	);
}

// phpcs:ignore WordPress.Security.NonceVerification.Recommended -- a test switch, read only
if ( isset( $_GET['wphx_translate_early'] ) ) {
	__( 'Skip to content', 'quiet-press' );
}

set_error_handler(
	static function ( $severity, $message ) {
		$GLOBALS['wphx_observed']['notices'][] = 'php: ' . $message;
		return false;
	}
);

add_action(
	'shutdown',
	static function () {
		if ( 'cli' === PHP_SAPI || is_admin() || wp_doing_ajax() || defined( 'REST_REQUEST' ) || wp_doing_cron() ) {
			return;
		}
		echo "\n<!-- wphx-observed " . wp_json_encode( $GLOBALS['wphx_observed'] ) . " -->\n";
	}
);

// phpcs:ignore WordPress.Security.NonceVerification.Recommended -- a test switch, read only
$wphx_link = isset( $_GET['wphx_link'] ) ? sanitize_key( wp_unslash( $_GET['wphx_link'] ) ) : '';
if ( '' !== $wphx_link ) {
	add_filter(
		'post_link',
		static function () use ( $wphx_link ) {
			$links = array(
				'js'     => 'javascript:alert(1)',
				'quote'  => '/"/other.test/x',
				'entity' => '/&#47;other.test/x',
			);
			return $links[ $wphx_link ] ?? '//other.test/x';
		}
	);
}

// phpcs:ignore WordPress.Security.NonceVerification.Recommended -- a test switch, read only
if ( isset( $_GET['wphx_home'] ) ) {
	add_filter(
		'home_url',
		static function ( $url, $path ) {
			return '/' === $path ? 'javascript:alert(1)' : $url;
		},
		10,
		2
	);
}

// phpcs:ignore WordPress.Security.NonceVerification.Recommended -- a test switch, read only
if ( isset( $_GET['wphx_loop_start'] ) ) {
	foreach ( array( 'loop_start', 'loop_end', 'loop_no_results' ) as $wphx_loop_hook ) {
		add_action(
			$wphx_loop_hook,
			static function () use ( $wphx_loop_hook ) {
				echo '<!-- ' . esc_html( $wphx_loop_hook ) . ' -->';
			}
		);
	}
}
