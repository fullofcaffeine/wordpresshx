<?php
/**
 * A Slovenian core translation without messages, in WordPress's PHP
 * translation format. WordPress lets a site use a language only when
 * WP_LANG_DIR holds its core translation (sanitize_option() of WPLANG checks
 * get_available_languages()), so scripts/scaffold/test-theme.py puts this
 * file in wp-content/languages/ before it switches the site to Slovenian.
 * Core's own texts, such as the comment form's, stay English.
 *
 * @package quiet-press
 */

return array(
	'language'     => 'sl_SI',
	'plural-forms' => 'nplurals=4; plural=(n%100==1 ? 0 : n%100==2 ? 1 : n%100==3 || n%100==4 ? 2 : 3);',
	'messages'     => array(),
);
