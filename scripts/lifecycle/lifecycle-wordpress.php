<?php

declare(strict_types=1);

// Test-only helper for the lifecycle WordPress check, run with PHP inside the
// WordPress 7.0 container. Each command prints one JSON object as its last line.
//
//   activate <plugin> <network:0|1>
//       What the Activate (or Network Activate) link of the Plugins screen
//       does: activate_plugin(), with its output captured.
//   deactivate <plugin> <network:0|1>
//       What the Deactivate link does: deactivate_plugins(), not silent.
//       Both take a site ID as a third argument, for a site of the network.
//   scrape <plugin> [<argument>]
//       What the Plugins screen does after a failed activation
//       (error_scrape in wp-admin/plugins.php): include the inactive plugin
//       with plugin_sandbox_scrape() and fire activate_<plugin> without an
//       argument, or with the given text as a wrongly typed one. Prints the
//       _doing_it_wrong() reports and the output.
//   remove <plugin>
//       What the Delete link does after the plugin is inactive:
//       delete_plugins(), which runs uninstall_plugin() and so the plugin's
//       uninstall.php, then deletes the files. Run it as www-data. PHP's
//       error log goes to a file for this request; its lines are printed.
//   seed <name> <value>
//       Store an option on every site (add_option, not autoloaded).
//   state <name>...
//       Each option's raw database value on every site, or null when it has
//       no row, and the network option lifecycle_probe_cleaned.
//   forget <name>...
//       Delete each option on every site, and each network option.
//   charset <value>
//       Set the blog_charset option of the main site.
//   network
//       Turn the single site into a multisite network of subdirectory sites,
//       as Tools > Network Setup and the wp-config.php lines it prints do.
//   sites
//       On the network, add the sites /two/ and /three/.

if ($argc < 2) {
    fwrite(STDERR, "usage: lifecycle-wordpress.php activate|deactivate <plugin> <0|1> [<site>] | scrape <plugin> [<argument>] | remove <plugin> | seed <name> <value> | state <name>... | forget <name>... | charset <value> | network | sites\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpresshx.test';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/wp-admin/plugins.php';
$_SERVER['SERVER_NAME'] = 'wordpresshx.test';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';
// wp_insert_site() logs the address of the request that creates a site.
$_SERVER['REMOTE_ADDR'] = '127.0.0.1';

$command = $argv[1];
$log = null;
if ('remove' === $command) {
    // The Plugins screen is an admin request.
    define('WP_ADMIN', true);
    $log = tempnam(sys_get_temp_dir(), 'wordpresshx-lifecycle-log');
    ini_set('error_log', $log);
}
if ('network' === $command) {
    // As wp-admin/network.php defines it.
    define('WP_INSTALLING_NETWORK', true);
}

require '/var/www/html/wp-load.php';
require_once ABSPATH . 'wp-admin/includes/admin.php';

$admin = get_user_by('login', 'wordpresshx_admin');
if (!$admin) {
    fwrite(STDERR, "the harness administrator is missing\n");
    exit(1);
}
wp_set_current_user($admin->ID);

/** @return list<int> */
function wordpresshx_sites(): array
{
    return is_multisite() ? array_map('intval', get_sites(array('fields' => 'ids', 'number' => 0))) : array(get_current_blog_id());
}

/** Call `$callback` with each site ID, on that site; switch_to_blog exists only on multisite. */
function wordpresshx_each_site(callable $callback): void
{
    foreach (wordpresshx_sites() as $site) {
        if (is_multisite()) {
            switch_to_blog($site);
        }
        $callback($site);
        if (is_multisite()) {
            restore_current_blog();
        }
    }
}

if (('activate' === $command || 'deactivate' === $command) && (4 === $argc || 5 === $argc)) {
    if (5 === $argc) {
        switch_to_blog((int) $argv[4]);
    }
    $plugin = $argv[2];
    $network = '1' === $argv[3];
    ob_start();
    $result = 'activate' === $command ? activate_plugin($plugin, '', $network, false) : deactivate_plugins($plugin, false, $network);
    $output = (string) ob_get_clean();
    echo wp_json_encode(
        array(
            'active' => is_plugin_active($plugin),
            'activeForNetwork' => is_multisite() && is_plugin_active_for_network($plugin),
            'error' => is_wp_error($result) ? $result->get_error_code() : null,
            'outputBytes' => strlen($output),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('scrape' === $command && ($argc === 3 || $argc === 4)) {
    $plugin = $argv[2];
    $reports = array();
    add_action(
        'doing_it_wrong_run',
        static function ($function_name, $message) use (&$reports): void {
            $reports[] = $message;
        },
        10,
        2
    );
    // Report through the action only: WP_DEBUG would also print the notice.
    add_filter('doing_it_wrong_trigger_error', '__return_false');
    ob_start();
    plugin_sandbox_scrape($plugin);
    if (3 === $argc) {
        do_action("activate_{$plugin}");
    } else {
        do_action("activate_{$plugin}", $argv[3]);
    }
    $output = (string) ob_get_clean();
    echo wp_json_encode(array('outputBytes' => strlen($output), 'reports' => $reports), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('remove' === $command && 3 === $argc) {
    $plugin = $argv[2];
    ob_start();
    $deleted = delete_plugins(array($plugin));
    $output = (string) ob_get_clean();
    wp_clean_plugins_cache(false);
    $lines = array();
    foreach (explode("\n", trim((string) file_get_contents($log))) as $line) {
        // Drop PHP's timestamp prefix.
        if ('' !== $line) {
            $lines[] = preg_replace('/^\[[^\]]*\] /', '', $line);
        }
    }
    echo wp_json_encode(
        array(
            'deleted' => true === $deleted,
            'directoryExists' => file_exists(WP_PLUGIN_DIR . '/' . dirname($plugin)),
            'log' => $lines,
            'outputBytes' => strlen($output),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('seed' === $command && 4 === $argc) {
    wordpresshx_each_site(
        static function () use ($argv): void {
            delete_option($argv[2]);
            add_option($argv[2], $argv[3], '', false);
        }
    );
    echo wp_json_encode(array('seeded' => wordpresshx_sites())), "\n";
    exit(0);
}

if ('state' === $command && $argc > 2) {
    global $wpdb;
    $sites = array();
    wordpresshx_each_site(
        static function (int $site) use ($argv, $wpdb, &$sites): void {
            $rows = array();
            foreach (array_slice($argv, 2) as $name) {
                // get_row, not get_var: get_var reports an empty value as null.
                $row = $wpdb->get_row($wpdb->prepare("SELECT option_value FROM {$wpdb->options} WHERE option_name = %s", $name), ARRAY_A);
                $rows[$name] = null === $row ? null : $row['option_value'];
            }
            $sites[(string) $site] = $rows;
        }
    );
    $cleaned = get_site_option('lifecycle_probe_cleaned', null);
    echo wp_json_encode(array('sites' => $sites, 'cleaned' => $cleaned), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('forget' === $command && $argc > 2) {
    wordpresshx_each_site(
        static function () use ($argv): void {
            foreach (array_slice($argv, 2) as $name) {
                delete_option($name);
            }
        }
    );
    foreach (array_slice($argv, 2) as $name) {
        delete_site_option($name);
    }
    echo wp_json_encode(array('forgotten' => array_slice($argv, 2))), "\n";
    exit(0);
}

if ('charset' === $command && 3 === $argc) {
    update_option('blog_charset', $argv[2]);
    echo wp_json_encode(array('charset' => get_option('blog_charset'))), "\n";
    exit(0);
}

if ('network' === $command && 2 === $argc) {
    if (is_multisite()) {
        fwrite(STDERR, "the site is a network already\n");
        exit(1);
    }
    require_once ABSPATH . 'wp-admin/includes/upgrade.php';
    require_once ABSPATH . 'wp-admin/includes/network.php';
    // Tools > Network Setup: the network tables, then the network itself.
    foreach ($wpdb->tables('ms_global') as $table => $prefixed_table) {
        $wpdb->$table = $prefixed_table;
    }
    install_network();
    $result = populate_network(1, 'wordpresshx.test', 'wordpresshx@example.invalid', 'WordPressHx Network', '/', false);
    if (is_wp_error($result)) {
        fwrite(STDERR, $result->get_error_message() . "\n");
        exit(1);
    }
    // The wp-config.php lines that the Network Setup screen asks for.
    $config = '/var/www/html/wp-config.php';
    $lines = "define( 'MULTISITE', true );\n"
        . "define( 'SUBDOMAIN_INSTALL', false );\n"
        . "define( 'DOMAIN_CURRENT_SITE', 'wordpresshx.test' );\n"
        . "define( 'PATH_CURRENT_SITE', '/' );\n"
        . "define( 'SITE_ID_CURRENT_SITE', 1 );\n"
        . "define( 'BLOG_ID_CURRENT_SITE', 1 );\n";
    $source = (string) file_get_contents($config);
    $marker = "/* That's all, stop editing!";
    if (false === strpos($source, $marker)) {
        fwrite(STDERR, "wp-config.php has no stop-editing line\n");
        exit(1);
    }
    file_put_contents($config, str_replace($marker, $lines . $marker, $source));
    echo wp_json_encode(array('network' => true)), "\n";
    exit(0);
}

if ('sites' === $command && 2 === $argc) {
    $created = array();
    foreach (array('/two/', '/three/') as $path) {
        $site = wp_insert_site(array('domain' => 'wordpresshx.test', 'path' => $path, 'title' => trim($path, '/'), 'user_id' => $admin->ID));
        if (is_wp_error($site)) {
            fwrite(STDERR, $site->get_error_message() . "\n");
            exit(1);
        }
        $created[] = $site;
    }
    echo wp_json_encode(array('multisite' => is_multisite(), 'sites' => wordpresshx_sites(), 'created' => $created)), "\n";
    exit(0);
}

fwrite(STDERR, "unknown command\n");
exit(2);
