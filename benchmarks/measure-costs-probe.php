<?php
/**
 * The must-use plugin that benchmarks/measure-costs.py installs in its
 * WordPress site. It does two things for a request whose `costs` cookie is
 * "<variant>.<phase>.<page>", such as "haxe.count.block":
 *
 * - It makes that variant the only active plugin. Both variants stay in the
 *   plugins folder, so they share one site, one database and one opcode cache,
 *   and requests to them can alternate.
 * - After everything else in the request, it writes one line of JSON to
 *   /tmp/wordpresshx-costs.jsonl. The time and the memory are read first, so
 *   the counting below them is not part of them. The counting itself runs only
 *   in the phase "count".
 *
 * It costs every variant the same.
 *
 * @package WordPressHx
 */

define( 'DISABLE_WP_CRON', true );
define( 'WP_HTTP_BLOCK_EXTERNAL', true );

list( $costs_variant, $costs_phase, $costs_page ) = explode( '.', ( $_COOKIE['costs'] ?? '' ) . '..' );

// The phase "compile": every PHP file loaded from here on, the plugin's among
// them, is compiled in the request, as on a host without an opcode cache.
if ( 'compile' === $costs_phase ) {
	ini_set( 'opcache.enable', '0' );
}

add_filter(
	'pre_option_active_plugins',
	static function () use ( $costs_variant ) {
		return in_array( $costs_variant, array( 'haxe', 'twin' ), true ) ? array( $costs_variant . '/recipe-cards.php' ) : array();
	}
);

add_action(
	'shutdown',
	static function () use ( $costs_variant, $costs_phase, $costs_page ) {
		$milliseconds = 1000 * ( microtime( true ) - $_SERVER['REQUEST_TIME_FLOAT'] );
		$peak         = memory_get_peak_usage();
		if ( '' === $costs_phase ) {
			return;
		}
		$line = array(
			'variant'      => $costs_variant,
			'phase'        => $costs_phase,
			'page'         => $costs_page,
			'milliseconds' => $milliseconds,
			'peakMemory'   => $peak,
		);
		if ( 'count' === $costs_phase ) {
			$folder   = WP_PLUGIN_DIR . '/' . $costs_variant . '/';
			$included = get_included_files();
			$own      = array();
			foreach ( $included as $file ) {
				if ( '' !== $costs_variant && str_starts_with( $file, $folder ) ) {
					$own[ substr( $file, strlen( $folder ) ) ] = filesize( $file );
				}
			}
			$types     = array_merge( get_declared_classes(), get_declared_interfaces(), get_declared_traits() );
			$functions = get_defined_functions()['user'];
			$is_own    = static function ( $reflection ) use ( $folder ) {
				return str_starts_with( (string) $reflection->getFileName(), $folder );
			};
			$hooks     = 0;
			foreach ( $GLOBALS['wp_filter'] as $hook ) {
				foreach ( $hook->callbacks as $callbacks ) {
					$hooks += count( $callbacks );
				}
			}
			$line += array(
				'files'        => count( $included ),
				'ownFiles'     => (object) $own,
				'ownTypes'     => count( array_filter( $types, static fn( $name ) => $is_own( new ReflectionClass( $name ) ) ) ),
				'ownFunctions' => count( array_filter( $functions, static fn( $name ) => $is_own( new ReflectionFunction( $name ) ) ) ),
				'types'        => count( $types ),
				'functions'    => count( $functions ),
				'hooks'        => $hooks,
				'queries'      => $GLOBALS['wpdb']->num_queries,
				'debug'        => WP_DEBUG,
				'opcache'      => (bool) ( opcache_get_status( false )['opcache_enabled'] ?? false ),
			);
		}
		file_put_contents( '/tmp/wordpresshx-costs.jsonl', wp_json_encode( $line ) . "\n", FILE_APPEND | LOCK_EX );
	},
	PHP_INT_MAX
);
