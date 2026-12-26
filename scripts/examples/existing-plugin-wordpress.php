<?php

declare(strict_types=1);

// Test-only helper for test-existing-plugin.py, run with PHP inside the WordPress container:
//
//   permalinks
//       Give posts an address with their name, as most sites have it. The addresses start with /index.php/, so the
//       web server needs no rewrite rules of its own.
//   price <product> <cents>
//       Change the price of a product, as the shop does.
//   stored
//       Print the names of the plugin's options, and whether WordPress has a rule for the addresses of offers.
//
// The last line of the output is one JSON value.

$command = $argv[1] ?? '';
$_SERVER['HTTP_HOST'] = 'wordpress-mariadb';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpress-mariadb';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

require '/var/www/html/wp-load.php';

if ('permalinks' === $command) {
    global $wp_rewrite;
    $wp_rewrite->set_permalink_structure('/index.php/%postname%/');
    flush_rewrite_rules();
    echo wp_json_encode(get_option('permalink_structure'), JSON_UNESCAPED_SLASHES), "\n";
    exit(0);
}

if ('price' === $command && 4 === $argc) {
    $prices = get_option('corner_shop_prices');
    $prices[$argv[2]] = (int) $argv[3];
    update_option('corner_shop_prices', $prices);
    echo wp_json_encode($prices), "\n";
    exit(0);
}

if ('stored' === $command) {
    global $wpdb;
    $rules = array_keys((array) get_option('rewrite_rules'));
    echo wp_json_encode(
        array(
            'options' => $wpdb->get_col("SELECT option_name FROM {$wpdb->options} WHERE option_name LIKE 'corner\\_shop%' ORDER BY option_name"),
            'offerAddresses' => array() !== preg_grep('/offers\\//', $rules),
        )
    ), "\n";
    exit(0);
}

fwrite(STDERR, "usage: existing-plugin-wordpress.php permalinks | price <product> <cents> | stored\n");
exit(2);
