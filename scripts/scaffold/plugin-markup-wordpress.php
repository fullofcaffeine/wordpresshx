<?php

declare(strict_types=1);

// WordPress-side observer for two `wphx build` plugins, typed-news and
// typed-shop, whose markup packages register TitleBadge.decorate on
// `the_title`. `activate <slug>` activates one plugin. `render`, run as a
// separate request after both are active, reports:
//
// - each plugin's filter alone, through WordPress's own apply_filters, with a
//   hostile title (the other plugin's callback is removed with remove_filter
//   and added back, which also exercises the callbacks' native identity);
// - get_the_title() of a post stored with a hostile title, through
//   typed-news's filter, after WordPress's own the_title formatting;
// - TitleBadge.card of each plugin called directly as public PHP with hostile
//   text, attribute, and URL values (a PHP caller is not bound by the Haxe
//   types, so the URL cases pass strings Url.literal would reject);
// - that both plugins' copies of the shared helper class are loaded.
//
// `without-mbstring`, run with mb_convert_case disabled while both plugins are
// active, reports which of them registered its callback, what an administrator
// reads in the admin notices, and how activating typed-shop again ends.
//
// WordPress's own esc_html, esc_attr, and esc_url do the escaping. The
// expected HTML is written by hand in test-plugin-markup-wordpress.sh.

if (!(($argc === 3 && $argv[1] === 'activate' && preg_match('/^[a-z0-9]+(?:-[a-z0-9]+)*$/', $argv[2])) || ($argc === 2 && in_array($argv[1], array('render', 'without-mbstring'), true)))) {
    fwrite(STDERR, "usage: plugin-markup-wordpress.php activate <plugin-slug> | render | without-mbstring\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/plugin.php';

if ($argv[1] === 'activate') {
    $plugin_file = $argv[2] . '/' . $argv[2] . '.php';
    ob_start();
    $activation = activate_plugin($plugin_file, '', false, false);
    $activation_output = ob_get_clean();
    if (is_wp_error($activation)) {
        fwrite(STDERR, $activation->get_error_message() . "\n");
        exit(1);
    }
    echo wp_json_encode(
        array(
            'activationOutputBytes' => strlen((string) $activation_output),
            'pluginActive' => is_plugin_active($plugin_file),
        )
    ), "\n";
    exit(0);
}

if ($argv[1] === 'without-mbstring') {
    if (function_exists('mb_convert_case')) {
        throw new RuntimeException('mb_convert_case is not disabled');
    }
    $callbacks = array(
        'news' => has_filter('the_title', array('Typed\News\PrivateBridge', 'decorate')),
        'shop' => has_filter('the_title', array('Typed\Shop\PrivateBridge', 'decorate')),
    );
    wp_set_current_user(1);
    ob_start();
    do_action('all_admin_notices');
    $notices = (string) ob_get_clean();
    deactivate_plugins('typed-shop/typed-shop.php');
    add_filter(
        'wp_die_handler',
        static function (): callable {
            return static function ($message): void {
                throw new RuntimeException((string) $message);
            };
        }
    );
    $refusal = null;
    try {
        activate_plugin('typed-shop/typed-shop.php');
    } catch (RuntimeException $stopped) {
        $refusal = $stopped->getMessage();
    }
    echo wp_json_encode(
        array(
            'callbacks' => $callbacks,
            'notices' => $notices,
            'refusal' => $refusal,
            'shopActive' => is_plugin_active('typed-shop/typed-shop.php'),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

global $wp_version;

$plugins = array(
    'news' => array(
        'file' => 'typed-news/typed-news.php',
        'bridge' => 'Typed\News\PrivateBridge',
        'badge' => 'Typed\News\Markup\Hx_5_typed_4_news_6_markup_10_TitleBadge',
        'html' => 'Typed\News\Markup\Hx_6_shared_4_Html',
    ),
    'shop' => array(
        'file' => 'typed-shop/typed-shop.php',
        'bridge' => 'Typed\Shop\PrivateBridge',
        'badge' => 'Typed\Shop\Markup\Hx_5_typed_4_shop_6_markup_10_TitleBadge',
        'html' => 'Typed\Shop\Markup\Hx_6_shared_4_Html',
    ),
);
$hostile_text = '<script>alert("x")</script> & \'q\' café 🚀';
$hostile_attribute = 'x" onmouseover="alert(1)';

/**
 * The_title through WordPress with only one plugin's callback registered.
 * WordPress's own the_title formatting (wptexturize turns quotes into curly
 * quotes, convert_chars writes & as &#038;) runs before plugin callbacks of
 * the same priority; it is removed for this call so the callback receives the
 * hostile title unchanged.
 */
function only(array $plugins, string $keep, string $title, int $post_id): string
{
    $formatting = array('wptexturize', 'convert_chars');
    foreach ($formatting as $function) {
        if (!remove_filter('the_title', $function)) {
            throw new RuntimeException('the_title has no ' . $function . ' filter to remove');
        }
    }
    $others = array();
    foreach ($plugins as $name => $plugin) {
        if ($name !== $keep) {
            $callback = array($plugin['bridge'], 'decorate');
            if (!remove_filter('the_title', $callback, 10)) {
                throw new RuntimeException('the_title has no ' . $name . ' callback to remove');
            }
            $others[] = $callback;
        }
    }
    try {
        return (string) apply_filters('the_title', $title, $post_id);
    } finally {
        foreach ($others as $callback) {
            add_filter('the_title', $callback, 10, 2);
        }
        foreach ($formatting as $function) {
            add_filter('the_title', $function);
        }
    }
}

// Store the hostile title as written: this request has no user, so KSES would
// otherwise filter post titles on save (kses_init_filters).
kses_remove_filters();
$post_id = wp_insert_post(
    array(
        'post_title' => '<script>alert(1)</script> Fish & Chips',
        'post_status' => 'publish',
        'post_type' => 'post',
    ),
    true
);
if (is_wp_error($post_id)) {
    throw new RuntimeException($post_id->get_error_message());
}
remove_filter('the_title', array($plugins['shop']['bridge'], 'decorate'), 10);
$stored_title = get_the_title($post_id);
add_filter('the_title', array($plugins['shop']['bridge'], 'decorate'), 10, 2);

$cards = array();
foreach ($plugins as $name => $plugin) {
    $badge = $plugin['badge'];
    $cards[$name] = array(
        'hostile' => $badge::card($hostile_text, $hostile_attribute, '/news/7'),
        'urlJavascript' => $badge::card('Title', 'Label', 'javascript:alert(document.cookie)'),
        'urlAttributeBreakout' => $badge::card('Title', 'Label', '"><script>alert(1)</script>'),
        'urlSafeAbsolute' => $badge::card('Title', 'Label', 'https://example.test/news/7?mode=edit&from=hxx'),
    );
}

echo wp_json_encode(
    array(
        'wordpressVersion' => $wp_version,
        'active' => array(
            'news' => is_plugin_active($plugins['news']['file']),
            'shop' => is_plugin_active($plugins['shop']['file']),
        ),
        'callbacks' => array(
            'news' => has_filter('the_title', array($plugins['news']['bridge'], 'decorate')),
            'shop' => has_filter('the_title', array($plugins['shop']['bridge'], 'decorate')),
        ),
        'sharedHelpers' => class_exists($plugins['news']['html']) && class_exists($plugins['shop']['html']),
        'newsOnly' => only($plugins, 'news', $hostile_text, 42),
        'shopOnly' => only($plugins, 'shop', $hostile_attribute, 2147483647),
        'storedTitle' => $stored_title,
        'postId' => $post_id,
        'cards' => $cards,
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
