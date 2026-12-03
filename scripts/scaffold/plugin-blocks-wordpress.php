<?php

declare(strict_types=1);

// `activate` activates the generated plugin through WordPress. `probe`, run
// as a separate request, reports how WordPress registered the plugin's block:
// the registry entry and the editor script handle. This harness only
// observes; the plugin's own generated PHP registers the block on init.

if ($argc !== 4 || !in_array($argv[1], array('activate', 'probe'), true)
    || !preg_match('/^[a-z0-9]+(?:-[a-z0-9]+)*$/', $argv[2]) || !preg_match('/^[a-z0-9-]+\/[a-z0-9-]+$/', $argv[3])) {
    fwrite(STDERR, "usage: plugin-blocks-wordpress.php activate|probe <plugin-slug> <block-name>\n");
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

$mode = $argv[1];
$slug = $argv[2];
$blockName = $argv[3];
$pluginFile = $slug . '/' . $slug . '.php';

if ($mode === 'activate') {
    update_option('home', 'http://wordpress-mariadb', false);
    update_option('siteurl', 'http://wordpress-mariadb', false);
    update_user_option(1, 'show_welcome_panel', 0, true);
    ob_start();
    $activation = activate_plugin($pluginFile, '', false, false);
    $activationOutput = ob_get_clean();
    if (is_wp_error($activation)) {
        fwrite(STDERR, $activation->get_error_message() . "\n");
        exit(1);
    }
    echo wp_json_encode(
        array(
            'activationOutputBytes' => strlen((string) $activationOutput),
            'pluginActive' => is_plugin_active($pluginFile),
        )
    ), "\n";
    exit(0);
}

$block = WP_Block_Type_Registry::get_instance()->get_registered($blockName);
$scripts = wp_scripts();
$handles = $block === null ? array() : $block->editor_script_handles;
$registeredScripts = array();
foreach ($handles as $handle) {
    $script = $scripts->query($handle, 'registered');
    $registeredScripts[$handle] = $script === false ? null : array(
        'deps' => $script->deps,
        'src' => $script->src,
        'ver' => $script->ver,
    );
}

echo wp_json_encode(
    array(
        'block' => $block === null ? null : array(
            'category' => $block->category,
            'description' => $block->description,
            'editorScriptHandles' => $handles,
            'title' => $block->title,
        ),
        'pluginActive' => is_plugin_active($pluginFile),
        'scripts' => $registeredScripts,
        'wordpressVersion' => get_bloginfo('version'),
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
