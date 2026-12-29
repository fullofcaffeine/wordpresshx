<?php
/**
 * WordPress-side observer for the server HXX fixture plugin.
 *
 * `activate <plugin>` activates the plugin through WordPress. `render <plugin>`
 * runs in a fresh request and calls the generated markup functions with the
 * inputs below, so WordPress' own esc_html, esc_attr, esc_url, and
 * wp_kses_post do the escaping. A PHP caller is not bound by the Haxe types,
 * so the URL cases pass strings that Url.literal would reject: the URL sink
 * must still neutralize them. The TodoList cases put hostile strings inside
 * list items, conditional branches, and loop bodies, also in the fields of
 * a list of records, and the TodoCard.linked cases put them in a record's
 * URL, text and block content fields. Expected HTML is
 * written by hand in packages/hxx/scripts/test-server-wordpress.sh.
 */

declare(strict_types=1);

if ($argc !== 3 || !in_array($argv[1], array('activate', 'render'), true)) {
    fwrite(STDERR, "usage: probe.php activate|render <plugin>\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpresshx.test';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpresshx.test';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/plugin.php';

$mode = $argv[1];
$plugin = $argv[2];

if ($mode === 'activate') {
    ob_start();
    $result = activate_plugin($plugin, '', false, false);
    $unexpected_output = (string) ob_get_clean();
    echo wp_json_encode(
        array(
            'active' => is_plugin_active($plugin),
            'error' => is_wp_error($result) ? $result->get_error_code() : null,
            'outputBytes' => strlen($unexpected_output),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

global $wp_version;
$card = 'Hx_10_server_hxx_8_TodoCard';
$list = 'Hx_10_server_hxx_8_TodoList';
$hostile_text = '<script>alert("x")</script> & \'q\'';
$hostile_attribute = 'x" onmouseover="alert(1)';
$hostile_caption = '"><script>alert(1)</script>';
$hostile_nested = '<img src=x onerror=alert(1)>';
$rich_note = '<strong>kept</strong><script>alert(1)</script>'
    . '<a href="javascript:alert(2)" onclick="steal()">link</a>';

echo wp_json_encode(
    array(
        'active' => is_plugin_active($plugin),
        'classLoaded' => class_exists($card, false) && class_exists($list, false),
        'wordpressVersion' => $wp_version,
        'hostileText' => $card::page('plain', $hostile_text, '/todos/7'),
        'hostileAttribute' => $card::page($hostile_attribute, 'Title', '/todos/7'),
        'urlJavascript' => $card::page('plain', 'Title', 'javascript:alert(document.cookie)'),
        'urlJavascriptMixedCase' => $card::page('plain', 'Title', 'JaVaScRiPt:alert(1)'),
        'urlData' => $card::page('plain', 'Title', 'data:text/html;base64,PHNjcmlwdD4='),
        'urlAttributeBreakout' => $card::page('plain', 'Title', '"><script>alert(1)</script>'),
        'urlSafeAbsolute' => $card::page('plain', 'Title', 'https://example.test/todos/7?mode=edit&from=hxx'),
        'safePage' => $card::page('todo-page', 'Buy milk', '/todos/7'),
        'safeEncodedText' => $card::page('todo-page', 'Fish &amp; Chips', '/todos/7'),
        'safeCard' => $card::card('Buy milk', 'Groceries'),
        'withNote' => $card::withNote('Buy milk', $rich_note),
        'withNoteHostile' => $card::withNote($hostile_nested, '<em>ok</em>'),
        'photoFormHostile' => $card::photoForm(
            'javascript:alert(2)',
            'javascript:alert(3)',
            $hostile_caption,
            $hostile_attribute
        ),
        'photoFormSafe' => $card::photoForm(
            'https://example.test/photos?save=1&next=2',
            '/uploads/milk.png',
            'Photo of milk',
            'ready'
        ),
        'listHostile' => $list::list(
            $hostile_text,
            array($hostile_text, $hostile_attribute, $hostile_nested),
            3,
            true
        ),
        'listSafe' => $list::list('Today', array('Buy milk', 'Fish &amp; Chips'), 2, true),
        'listAllDone' => $list::list('Today', array('Buy milk'), 0, false),
        'listNoItems' => $list::list('Today', array(), 2, false),
        'listNegativeCount' => $list::list('Today', array('x'), -1, false),
        'badgeDone' => $list::badge('done', $hostile_text),
        'badgeLate' => $list::badge('late', $hostile_nested),
        'badgeOther' => $list::badge($hostile_caption, 'Plain'),
        'tagsHighlighted' => $list::tags(array($hostile_caption, 'ok'), true, -5),
        'tagsPlain' => $list::tags(array($hostile_attribute), false, 0),
        'summaryCount' => $list::summary(2, 'unused', array('a', '<b>')),
        'summaryLabel' => $list::summary(0, $hostile_text, array()),
        'gridHostile' => $list::grid(array($hostile_attribute, 'r'), array('1', $hostile_nested)),
        'rowsHostile' => $list::rows(
            $hostile_text,
            array(
                array('id' => 1, 'title' => $hostile_nested, 'state' => 'done'),
                array('id' => -2, 'title' => 'Fish &amp; Chips', 'state' => 'open'),
                // A PHP caller is not bound by the enum: the value still goes through esc_attr.
                array('id' => 3, 'title' => 'Plain', 'state' => $hostile_attribute),
            )
        ),
        'rowsEmpty' => $list::rows('Today', array()),
        'wrapperEmpty' => $card::wrapper('Hidden', ''),
        'wrapperZero' => $card::wrapper('Count', '0'),
        'wrapperContent' => $card::wrapper($hostile_text, '<p>Kept</p>'),
        // A record's fields: the URL field through esc_url, the text field
        // through esc_html, and the block content field as it is.
        'linkedHostile' => $card::linked(
            array(
                'title' => $hostile_text,
                'link' => 'javascript:alert(1)',
                'content' => '<p>Rendered <em>content</em></p>',
            )
        ),
        'linkedSafe' => $card::linked(
            array(
                'title' => 'Buy milk',
                'link' => 'https://example.test/todos/7?mode=edit&from=hxx',
                'content' => '',
            )
        ),
        'linkedListHostile' => $card::linkedList(
            array(
                array('title' => $hostile_nested, 'link' => '//other.test/x', 'content' => '<figure>kept</figure>'),
                array('title' => 'Fish &amp; Chips', 'link' => $hostile_caption, 'content' => ''),
            )
        ),
        'linkedListEmpty' => $card::linkedList(array()),
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
