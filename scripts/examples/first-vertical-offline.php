<?php
/**
 * A must-use plugin of the first-vertical check's PHP 7.4 site
 * (scripts/examples/test-first-vertical.py). It answers every request that
 * WordPress sends with an empty 200 response, without sending it. WordPress
 * raises a PHP warning when its update checks cannot reach WordPress.org, and
 * that check fails on any PHP warning, so its result must not depend on the
 * network.
 *
 * @package WordPressHx
 */

add_filter(
	'pre_http_request',
	static function () {
		return array(
			'headers'  => array(),
			'body'     => '',
			'response' => array(
				'code'    => 200,
				'message' => 'OK',
			),
			'cookies'  => array(),
			'filename' => null,
		);
	}
);
