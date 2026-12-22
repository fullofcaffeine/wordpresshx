<?php

declare(strict_types=1);

namespace Link\Board\Markup;

class Hx_9_adminurls_6_markup_5_Links {
	public static function core(string $label): string {
		return '<p><a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'edit.php' ) ) ) ) . '">' . \esc_html( $label ) . '</a> <a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'post-new.php' ) ) ) ) . '">Add a post</a> <a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'edit.php?post_type=page' ) ) ) ) . '">Pages</a> <a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'post-new.php?post_type=page' ) ) ) ) . '">Add a page</a></p>';
	}

	public static function settings(int $waiting): string {
		return '<span>' . \esc_html( (string) $waiting ) . ' links wait. <a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'options-general.php?page=link-board' ) ) ) ) . '">Settings</a> <a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'options-general.php?page=link-board-advanced' ) ) ) ) . '">Advanced</a></span>';
	}

	public static function tasks(string $label): string {
		return '<p><a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'edit.php?post_type=link_board_task' ) ) ) ) . '">' . \esc_html( $label ) . '</a> <a href="' . \esc_url( \preg_replace( '~^(?!(?=.{0,4096}\\z)(?:https?://|/(?!/)|#)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad]))*+\\z).*\\z~is', '', \strval( \admin_url( 'post-new.php?post_type=link_board_task' ) ) ) ) . '">Add a task</a></p>';
	}
}
