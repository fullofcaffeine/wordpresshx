<?php
/**
 * The stand-in for WordPress 7.0's wp-includes/compat.php, which WordPress
 * loads before any plugin. On PHP 7.4 it declares str_starts_with(), as
 * WordPress's own file does.
 */

if ( ! function_exists( 'str_starts_with' ) ) {
	function str_starts_with( $haystack, $needle ) {
		if ( '' === $needle ) {
			return true;
		}

		return 0 === strpos( $haystack, $needle );
	}
}
