<?php

declare(strict_types=1);

class Hx_10_server_hxx_8_TodoForm {
	public static function filter(): string {
		return '<form action="' . \esc_url( '/todos' ) . '"><label for="todo-words">Words</label><input type="search" id="todo-words" name="words"><label><input type="checkbox" name="late" value="1">Late only</label><input type="submit" value="Filter"><input type="button" value="Preview"></form>';
	}

	/**
	 * Takes each record parameter as an array of its fields, and each list of records as a list of such arrays.
	 *
	 * @param array<int, array{due: string, id: int, notify: bool, title: string}> $todos Read-only list of records.
	 */
	public static function table(array $todos): string {
		return '<table class="widefat striped"><caption>Open todos</caption><thead><tr><th scope="col">Todo</th><th scope="col" colspan="' . \esc_attr( (string) 2 ) . '">Due</th></tr></thead><tbody>' . \implode( '', \array_map( static function (array $todo): string {
			return '<tr data-todo="' . \esc_attr( (string) $todo['id'] ) . '"><th scope="row">' . \esc_html( $todo['title'] ) . '</th><td><form class="todo-due" method="post" action="' . \esc_url( \preg_replace( '~^(?:mailto|tel|sms):.*\\z~is', '', \preg_replace( '~^(?!(?=.{0,8192}\\z)[ \\t\\r\\n]*+(?:https?://(?![^/?#]* [^ \\t\\r\\n])|/(?!/)|(?:[?#]|[a-z0-9-]+\\.php(?=[/?#]|[ \\t\\r\\n]*+\\z))(?=[^:]*(?:/\\?|\\z))|(?:mailto|tel|sms):)(?:[-a-z0-9\\x7e+_.?#=!;,/:@$|*\'()\\[\\]\\x80-\\xff]|&(?!#|amp;#)|%(?!0[ad])| ++(?![\\t\\r\\n]|\\z))*+[ \\t\\r\\n]*+\\z).*\\z|^[ \\t\\r\\n]++|(?<![ \\t\\r\\n])[ \\t\\r\\n]++\\z~is', '', \strval( \admin_url( 'admin-post.php' ) ) ) ) ) . '"><input type="hidden" name="action" value="' . \esc_attr( 'todo-reschedule' ) . '"><input type="hidden" name="_wpnonce" value="' . \esc_attr( \wp_create_nonce( 'todo-reschedule' ) ) . '"><input type="hidden" name="todo" value="' . \esc_attr( (string) $todo['id'] ) . '"><input type="date" name="due" min="2026-01-01" max="2035-12-31" value="' . \esc_attr( $todo['due'] ) . '" aria-label="Due date">' . ( $todo['notify'] ? '<input type="checkbox" name="notify" value="1" aria-label="Notify" checked>' : '<input type="checkbox" name="notify" value="1" aria-label="Notify">' ) . '<button class="button">Save</button></form></td></tr>';
		}, $todos ) ) . '</tbody></table>';
	}
}
