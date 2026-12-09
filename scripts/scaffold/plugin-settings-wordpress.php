<?php

declare(strict_types=1);

// Test-only helper for the settings page lane, run with PHP inside the
// WordPress container:
//
//   subscriber <login> <password>   create a subscriber account
//   options <name>...               print each option's raw database value, or null without a row
//   read <name>...                  print what get_option returns after init without a default of its own,
//                                   with its PHP type, as other plugins' code reads the option
//   update <name> <json>            call update_option outside the admin, as cron or REST code would
//   store <name> <json>             store a value of any PHP type: update_option without the setting's
//                                   sanitize callback, as code that runs before init or a database import can
//   post <title> <content>          publish a post and print its ID
//   title <id>                      print get_the_title(), which applies the the_title filters
//
// Raw rows avoid get_option defaults and caches, so the lane sees exactly
// what options.php stored.

if ($argc < 2) {
    fwrite(STDERR, "usage: plugin-settings-wordpress.php subscriber <login> <password> | options <name>...\n");
    exit(2);
}

$_SERVER['HTTP_HOST'] = 'wordpresshx.test';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpresshx.test';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require_once '/var/www/html/wp-load.php';

$command = $argv[1];
if ('subscriber' === $command && 4 === $argc) {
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
    $user = get_userdata($user_id);
    echo wp_json_encode(
        array(
            'roles' => $user->roles,
            'manageOptions' => user_can($user_id, 'manage_options'),
        )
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

if ('read' === $command && $argc > 2) {
    $values = array();
    foreach (array_slice($argv, 2) as $name) {
        $value = get_option($name);
        $values[$name] = array(
            'type' => gettype($value),
            'value' => $value,
        );
    }
    echo wp_json_encode($values, JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('update' === $command && 4 === $argc) {
    global $wpdb;
    $updated = update_option($argv[2], json_decode($argv[3], true));
    $row = $wpdb->get_row(
        $wpdb->prepare("SELECT option_value FROM {$wpdb->options} WHERE option_name = %s", $argv[2]),
        ARRAY_A
    );
    echo wp_json_encode(
        array(
            'updated' => $updated,
            'stored' => null === $row ? null : $row['option_value'],
            'settingsErrorsLoaded' => function_exists('add_settings_error'),
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('store' === $command && 4 === $argc) {
    global $wpdb;
    remove_all_filters('sanitize_option_' . $argv[2]);
    $updated = update_option($argv[2], json_decode($argv[3], true));
    $row = $wpdb->get_row(
        $wpdb->prepare("SELECT option_value FROM {$wpdb->options} WHERE option_name = %s", $argv[2]),
        ARRAY_A
    );
    echo wp_json_encode(
        array(
            'updated' => $updated,
            'stored' => null === $row ? null : $row['option_value'],
        ),
        JSON_UNESCAPED_SLASHES
    ), "\n";
    exit(0);
}

if ('post' === $command && 4 === $argc) {
    $post_id = wp_insert_post(
        array(
            'post_title' => $argv[2],
            'post_content' => $argv[3],
            'post_status' => 'publish',
            'post_type' => 'post',
        ),
        true
    );
    if (is_wp_error($post_id)) {
        fwrite(STDERR, $post_id->get_error_message() . "\n");
        exit(1);
    }
    echo wp_json_encode(array('id' => $post_id)), "\n";
    exit(0);
}

if ('title' === $command && 3 === $argc) {
    echo wp_json_encode(array('title' => get_the_title((int) $argv[2])), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

fwrite(STDERR, "unknown command\n");
exit(2);
