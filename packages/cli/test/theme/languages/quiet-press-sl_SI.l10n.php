<?php
/**
 * The Slovenian translation of Quiet Press, written by hand in WordPress's
 * PHP translation format, which WordPress 7.0 loads before a .mo file of the
 * same name (load_textdomain(), the translation_file_format filter).
 * scripts/scaffold/test-theme.py puts it where WordPress.org language packs
 * put a theme's translations, wp-content/languages/themes/, and switches the
 * site language to Slovenian.
 *
 * Each key is a message that `wp i18n make-pot` finds in the built theme;
 * a plural message's key is its singular, and its value holds the four
 * Slovenian forms, separated by NUL. Slovenian chooses the third form for 3,
 * where the English rule would choose the second, so a page that shows
 * "3 komentarji" used this file's plural rule and the count of comments.
 * The translation of "Latest writing" holds <b> and &, which the theme must
 * print as text.
 *
 * In English: "Skip to content", "Primary menu", "Footer menu", "%s comment",
 * "Comments are closed.", "Latest writing", "All writing", "Results for %1$s",
 * "Nothing here yet.", "No. %1$d, %2$s", "Nothing here", "There is nothing at
 * this address on %1$s.", "Go to the front page", "%1$s is written in Haxe
 * with WordPressHx.", and the theme's name and description from style.css.
 *
 * @package quiet-press
 */

return array(
	'domain'       => 'quiet-press',
	'language'     => 'sl_SI',
	'plural-forms' => 'nplurals=4; plural=(n%100==1 ? 0 : n%100==2 ? 1 : n%100==3 || n%100==4 ? 2 : 3);',
	'messages'     => array(
		'Skip to content'                            => 'Preskoči na vsebino',
		'Primary menu'                               => 'Glavni meni',
		'Footer menu'                                => 'Meni v nogi',
		'%s comment'                                 => "%s komentar\0%s komentarja\0%s komentarji\0%s komentarjev",
		'Comments are closed.'                       => 'Komentarji so zaprti.',
		'Latest writing'                             => 'Najnovejši <b>zapisi</b> & beležke',
		'All writing'                                => 'Vsi zapisi',
		'Results for %1$s'                           => 'Zadetki za %1$s',
		'Nothing here yet.'                          => 'Tu še ni ničesar.',
		'No. %1$d, %2$s'                             => 'Št. %1$d, %2$s',
		'Nothing here'                               => 'Tu ni ničesar',
		'There is nothing at this address on %1$s.'  => 'Na tem naslovu na %1$s ni ničesar.',
		'Go to the front page'                       => 'Na prvo stran',
		'%1$s is written in Haxe with WordPressHx.'  => 'Stran %1$s je napisana v Haxe z WordPressHx.',
		'Quiet Press'                                => 'Tihi tisk',
		'A quiet reading theme, written in Haxe.'    => 'Tiha tema za branje, napisana v Haxe.',
	),
);
