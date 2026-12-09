<?php

declare(strict_types=1);

namespace Typed\News;

class PrivateBridge {
	private static bool $reporting = false;

	/**
	 * Calls decorate when the hook passes (string $title, int $postId); otherwise returns the first argument unchanged.
	 *
	 * @param mixed $title Value passed by the hook caller.
	 * @param mixed $postId Value passed by the hook caller.
	 * @return mixed The typed callback result, or the first argument unchanged.
	 */
	public static function decorate($title = null, $postId = null) {
		if ( \is_string( $title ) && ( \is_int( $postId ) || ( \is_string( $postId ) && (string) (int) $postId === $postId ) ) && (int) $postId >= -2147483648 && (int) $postId <= 2147483647 ) {
			return \Typed\News\Markup\Hx_5_typed_4_news_6_markup_10_TitleBadge::decorate( $title, (int) $postId );
		}
		if ( self::$reporting ) {
			return $title;
		}
		self::$reporting = true;
		try {
			\_doing_it_wrong( 'Typed\\News\\PrivateBridge::decorate', 'Typed News (typed-news): the_title passed arguments that do not match (string $title, int $postId); decorate was skipped and the first argument was returned unchanged.', '0.0.0' );
		} catch ( \Throwable $error ) {
			self::$reporting = false;
			throw $error;
		}
		self::$reporting = false;
		return $title;
	}
}
