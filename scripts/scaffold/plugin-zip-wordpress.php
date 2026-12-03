<?php

declare(strict_types=1);

// Install and remove a plugin ZIP inside WordPress 7.0 the way the admin
// screens do. Run it as the web server user (www-data), so WordPress writes
// the plugin directory with its direct filesystem method, as it does for an
// upload.
//
//   install <zip> ziparchive|pclzip
//       What wp-admin/update.php?action=upload-plugin does after the upload:
//       Plugin_Upgrader with a Plugin_Installer_Skin installs the file.
//       "pclzip" makes unzip_file() use PclZip, as on a host without the PHP
//       zip extension.
//   remove <plugin>
//       What the Deactivate and Delete links of wp-admin/plugins.php do:
//       deactivate_plugins() and then delete_plugins().
//   update-check
//       What wp_update_plugins() sends to the WordPress.org plugin update
//       check when its twelve-hour timer runs out. The request is captured
//       before it leaves the site and answered with an empty 200 response, so
//       WordPress records no update and does not retry over plain HTTP.
//
// The last line of the output is one JSON object. Before it, install prints
// the HTML that the upload screen shows the administrator; the skin flushes
// every output buffer, so it cannot be captured here.

$command = $argv[1] ?? '';
$valid = ($command === 'install' && $argc === 4 && in_array($argv[3], array('ziparchive', 'pclzip'), true))
    || ($command === 'remove' && $argc === 3)
    || ($command === 'update-check' && $argc === 2);
if (!$valid) {
    fwrite(STDERR, "usage: plugin-zip-wordpress.php install <zip> ziparchive|pclzip | remove <plugin> | update-check\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpresshx.test';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = $command === 'install' ? '/wp-admin/update.php?action=upload-plugin' : '/wp-admin/plugins.php';
$_SERVER['SERVER_NAME'] = 'wordpresshx.test';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/admin.php';
require_once ABSPATH . 'wp-admin/includes/class-wp-upgrader.php';

// Installing a local ZIP needs no network. After an install WordPress checks
// api.wordpress.org for core, plugin, and theme updates; the test site skips
// those checks and refuses any other outbound request, so the result does
// not depend on the network.
remove_action('upgrader_process_complete', 'wp_version_check', 10);
remove_action('upgrader_process_complete', 'wp_update_plugins', 10);
remove_action('upgrader_process_complete', 'wp_update_themes', 10);
add_filter(
    'pre_http_request',
    static function () {
        return new WP_Error('wordpresshx_offline', 'The test site makes no outbound HTTP requests.');
    }
);

$admin = get_user_by('login', 'wordpresshx_admin');
if (!$admin) {
    fwrite(STDERR, "the harness administrator is missing\n");
    exit(1);
}
wp_set_current_user($admin->ID);

$error = static function ($value): ?array {
    if (is_wp_error($value)) {
        return array('code' => $value->get_error_code(), 'message' => $value->get_error_message());
    }
    return null;
};

$tree = static function (string $directory): array {
    $files = array();
    if (!is_dir($directory)) {
        return $files;
    }
    $iterator = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($directory, FilesystemIterator::SKIP_DOTS));
    foreach ($iterator as $file) {
        if ($file->isFile()) {
            $relative = substr($file->getPathname(), strlen($directory) + 1);
            $files[str_replace(DIRECTORY_SEPARATOR, '/', $relative)] = hash_file('sha256', $file->getPathname());
        }
    }
    ksort($files, SORT_STRING);
    return $files;
};

if ($command === 'update-check') {
    $requests = array();
    // Priority 11 runs after the offline filter above and replaces its error.
    add_filter(
        'pre_http_request',
        static function ($preempt, $args, $url) use (&$requests) {
            $requests[] = array('args' => $args, 'url' => $url);
            return array(
                'headers' => array(),
                'body' => '',
                'response' => array('code' => 200, 'message' => 'OK'),
                'cookies' => array(),
                'filename' => null,
            );
        },
        11,
        3
    );
    delete_site_transient('update_plugins');
    wp_update_plugins();
    $sent = isset($requests[0]['args']['body']['plugins']) ? json_decode($requests[0]['args']['body']['plugins'], true) : null;
    echo wp_json_encode(
        array(
            'requests' => array_map(
                static function (array $request): array {
                    return array('method' => $request['args']['method'], 'url' => $request['url']);
                },
                $requests
            ),
            // The plugin list in the request: compact('plugins', 'active') in wp_update_plugins().
            'sent' => $sent,
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ($command === 'install') {
    $package = $argv[2];
    if ($argv[3] === 'pclzip') {
        add_filter('unzip_file_use_ziparchive', '__return_false');
    }
    $skin = new Plugin_Installer_Skin(
        array(
            'type' => 'upload',
            'title' => 'Upload Plugin',
            'url' => 'update.php?action=upload-plugin',
            'nonce' => 'plugin-upload',
            'overwrite' => '',
        )
    );
    $upgrader = new Plugin_Upgrader($skin);
    $result = $upgrader->install($package, array('overwrite_package' => ''));
    $plugin = $upgrader->plugin_info();
    $plugins = get_plugins();
    echo "\n", wp_json_encode(
        array(
            'canUploadPlugins' => current_user_can('upload_plugins'),
            // A failed install returns false and keeps its WP_Error on the skin.
            'error' => $error(is_wp_error($result) ? $result : $skin->result),
            'files' => $plugin ? $tree(WP_PLUGIN_DIR . '/' . dirname($plugin)) : array(),
            'name' => $plugin && isset($plugins[$plugin]) ? $plugins[$plugin]['Name'] : null,
            // Only _unzip_file_pclzip() loads PclZip, so this names the extractor that ran.
            'pclZipLoaded' => class_exists('PclZip', false),
            'plugin' => $plugin,
            'result' => $result === true,
            'zipArchiveAvailable' => class_exists('ZipArchive', false),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

$plugin = $argv[2];
$active_before = is_plugin_active($plugin);
deactivate_plugins($plugin, false, false);
$active_after = is_plugin_active($plugin);
ob_start();
$deleted = delete_plugins(array($plugin));
$output = (string) ob_get_clean();
wp_clean_plugins_cache(false);
echo wp_json_encode(
    array(
        'activeAfterDeactivate' => $active_after,
        'activeBefore' => $active_before,
        'canDeletePlugins' => current_user_can('delete_plugins'),
        'deleted' => $deleted === true,
        'directoryExists' => file_exists(WP_PLUGIN_DIR . '/' . dirname($plugin)),
        'error' => $error($deleted),
        'listed' => array_key_exists($plugin, get_plugins()),
        'outputBytes' => strlen($output),
    ),
    JSON_UNESCAPED_SLASHES
), "\n";
