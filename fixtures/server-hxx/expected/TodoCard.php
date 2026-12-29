<?php

declare(strict_types=1);

class Hx_10_server_hxx_8_TodoCard {
	public static function card(string $title, string $label): string {
		return '<article class="todo-card" aria-label="' . \esc_attr( $label ) . '" data-state="open"><h2>' . \esc_html( $title ) . '</h2><p>Tom &amp; Jerry\'s "list" &lt;draft&gt;</p><hr><a href="/todos?view=all&amp;sort=new">All tasks</a><button type="button" disabled>Done</button></article>';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{content: string, link: string, title: string} $post Read-only record.
	 */
	public static function entry(array $post): string {
		return '<article class="todo-entry"><h2><a href="' . \esc_url( $post['link'] ) . '">' . \esc_html( $post['title'] ) . '</a></h2><div class="entry-content">' . $post['content'] . '</div></article>';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{content: string, link: string, title: string} $post Read-only record.
	 */
	public static function linked(array $post): string {
		return '<article class="todo-linked"><h2><a href="' . \esc_url( $post['link'] ) . '">' . \esc_html( $post['title'] ) . '</a></h2>' . $post['content'] . '</article>';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{link: string, title: string} $card Read-only record.
	 */
	public static function linkedCard(array $card): string {
		return '<p class="todo-linked-card"><a href="' . \esc_url( $card['link'] ) . '">' . \esc_html( $card['title'] ) . '</a></p>';
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{content: string, link: string, title: string}> $posts Read-only list of records.
	 */
	public static function linkedList(array $posts): string {
		return '<ul class="todo-linked-list">' . \implode( '', \array_map( static function (array $post): string {
			return '<li><a href="' . \esc_url( $post['link'] ) . '">' . \esc_html( $post['title'] ) . '</a>' . $post['content'] . '</li>';
		}, $posts ) ) . '</ul>';
	}

	public static function page(string $pageClass, string $title, string $detailsUrl): string {
		return '<main class="' . \esc_attr( $pageClass ) . '"><h1>' . \esc_html( $title ) . '</h1><a href="' . \esc_url( $detailsUrl ) . '">Open task</a></main>';
	}

	/**
	 * Takes each record parameter as an array of its fields.
	 *
	 * @param array{pageLinks: string, postClass: string, title: string} $post Read-only record.
	 */
	public static function paged(array $post): string {
		return '<article class="' . \esc_attr( 'todo-paged ' . $post['postClass'] ) . '"><h2>' . \esc_html( $post['title'] ) . '</h2>' . $post['pageLinks'] . '</article>';
	}

	public static function photoForm(string $formUrl, string $photoUrl, string $caption, string $state): string {
		return '<form class="photo" action="' . \esc_url( \preg_replace( '~^(?:mailto|tel|sms):.*\\z~is', '', $formUrl ) ) . '" method="post" data-state="' . \esc_attr( $state ) . '"><img src="' . \esc_url( \preg_replace( '~^(?:mailto|tel|sms):.*\\z~is', '', $photoUrl ) ) . '" alt="' . \esc_attr( $caption ) . '"><button type="submit" aria-label="' . \esc_attr( $caption ) . '">Save</button></form>';
	}

	public static function withNote(string $title, string $note): string {
		return '<section class="todo-note">' . self::card( $title, $title ) . '<div class="note">' . \wp_kses_post( $note ) . '</div><a href="' . \esc_url( 'https://example.test/help' ) . '">Help</a></section>';
	}

	public static function wrapper(string $title, string $content): string {
		if ( '' === $content ) {
			return '';
		} else {
			return '<div class="todo-wrapper"><h3>' . \esc_html( $title ) . '</h3>' . $content . '</div>';
		}
	}
}
