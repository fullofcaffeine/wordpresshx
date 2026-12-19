<?php

declare(strict_types=1);

// The WordPress side of test-plugin-block-supports.py, run in the WordPress
// container:
//
//   <plugin-slug>
//       The active theme (its stylesheet, and whether it has a theme.json,
//       which turns on the editor's spacing controls), and for every block of
//       the plugin its `supports`, `styles` and `variations` as WP_Block_Type
//       holds them and as get_block_editor_server_block_settings() gives the
//       block editor.
//
// This harness only observes: the plugin's own generated PHP registers its
// blocks on init.

if ($argc !== 2 || !preg_match('/^[a-z0-9]+(?:-[a-z0-9]+)*$/', $argv[1])) {
    fwrite(STDERR, "usage: plugin-block-supports-wordpress.php <plugin-slug>\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/post.php';

$slug = $argv[1];
$editorSettings = get_block_editor_server_block_settings();
$blocks = array();
foreach (WP_Block_Type_Registry::get_instance()->get_all_registered() as $name => $type) {
    if (0 !== strpos($name, $slug . '/')) {
        continue;
    }
    $blocks[$name] = array(
        'registered' => array('supports' => $type->supports, 'styles' => $type->styles, 'variations' => $type->variations),
        'editor' => array(
            'supports' => $editorSettings[$name]['supports'] ?? null,
            'styles' => $editorSettings[$name]['styles'] ?? array(),
            'variations' => $editorSettings[$name]['variations'] ?? array(),
        ),
    );
}
ksort($blocks);
echo wp_json_encode(
    array(
        'theme' => array('stylesheet' => get_stylesheet(), 'hasThemeJson' => wp_theme_has_theme_json()),
        'blocks' => $blocks,
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
