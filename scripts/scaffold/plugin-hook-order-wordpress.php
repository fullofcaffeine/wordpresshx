<?php

declare(strict_types=1);

// Applies each named filter to '' in WordPress and prints what it returns.
// The scaffold lane's plugins put two callbacks on such a filter at one
// priority, and each appends its own mark, so the result shows the order in
// which WordPress ran them.
if ($argc < 2) {
    fwrite(STDERR, "usage: plugin-hook-order-wordpress.php <filter>...\n");
    exit(2);
}
$hookNames = array_slice($argv, 1);
foreach ($hookNames as $hookName) {
    if (!preg_match('/^[a-z0-9_]+$/', $hookName)) {
        fwrite(STDERR, "filter name is invalid\n");
        exit(2);
    }
}

require '/var/www/html/wp-load.php';

$trails = array();
foreach ($hookNames as $hookName) {
    $trails[$hookName] = apply_filters($hookName, '');
}

echo wp_json_encode(array(
    'trails' => $trails,
    'wordpressVersion' => get_bloginfo('version'),
), JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE), "\n";
