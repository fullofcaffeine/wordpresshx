<?php

declare(strict_types=1);

// Test-only helper for the first-vertical WordPress check, run with PHP inside
// the WordPress container:
//
//   prepare <subscriber-login> <subscriber-password>
//       Serve the site as http://wordpress-mariadb, the name the Playwright
//       container reaches it by, and create a subscriber account.
//   options <name>...
//       Print each option's raw database value, or null when it has no row.
//
// The plugin itself is installed, activated and removed through WordPress's
// own installer and plugin functions (plugin-zip-wordpress.php and
// activate-plugin.php); this helper never touches its files.

if ($argc < 2) {
    fwrite(STDERR, "usage: first-vertical-wordpress.php prepare <login> <password> | options <name>...\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

$command = $argv[1];
if ('prepare' === $command && 4 === $argc) {
    update_option('home', 'http://wordpress-mariadb', false);
    update_option('siteurl', 'http://wordpress-mariadb', false);
    $user_id = wp_insert_user(
        array(
            'user_login' => $argv[2],
            'user_pass' => $argv[3],
            'user_email' => $argv[2] . '@example.invalid',
            'role' => 'subscriber',
        )
    );
    if (is_wp_error($user_id)) {
        fwrite(STDERR, $user_id->get_error_message() . "\n");
        exit(1);
    }
    echo wp_json_encode(
        array(
            'home' => home_url(),
            'subscriber' => array(
                'roles' => get_userdata($user_id)->roles,
                'editPosts' => user_can($user_id, 'edit_posts'),
                'manageOptions' => user_can($user_id, 'manage_options'),
            ),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('options' === $command && $argc > 2) {
    global $wpdb;
    $rows = array();
    foreach (array_slice($argv, 2) as $name) {
        // get_row, not get_var: get_var reports an empty value as null.
        $row = $wpdb->get_row(
            $wpdb->prepare("SELECT option_value FROM {$wpdb->options} WHERE option_name = %s", $name),
            ARRAY_A
        );
        $rows[$name] = null === $row ? null : $row['option_value'];
    }
    echo wp_json_encode($rows, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

fwrite(STDERR, "unknown command\n");
exit(2);
