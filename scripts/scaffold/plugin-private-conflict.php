<?php

declare(strict_types=1);

// marker: another private runtime declared other polyfills. function (PHP 7.4
// only): code other than WordPress declared str_starts_with() first. none:
// nothing did.
if ($argc !== 4 || !is_file($argv[1]) || !in_array($argv[3], array('marker', 'function', 'none'), true)) {
    fwrite(STDERR, "usage: plugin-private-conflict.php <plugin-root> <bridge-class> marker|function|none\n");
    exit(2);
}

$bridgeClass = $argv[2];
if (!preg_match('/^[A-Za-z_][A-Za-z0-9_]*(?:\\\\[A-Za-z_][A-Za-z0-9_]*)+$/', $bridgeClass)) {
    fwrite(STDERR, "invalid bridge class\n");
    exit(2);
}

define('ABSPATH', __DIR__ . '/fixture-wordpress/');
if ('marker' === $argv[3]) {
    define('WORDPRESSHX_PRIVATE_POLYFILLS_V1_SHA256', str_repeat('0', 64));
} elseif ('function' === $argv[3]) {
    function str_starts_with($haystack, $needle)
    {
        return false;
    }
}
$registeredFilters = array();
$registeredActions = array();

function add_filter(string $hookName, array $callback, int $priority = 10, int $acceptedArgs = 1): bool
{
    global $registeredFilters;
    $registeredFilters[] = array($hookName, $callback, $priority, $acceptedArgs);
    return true;
}

function add_action(string $hookName, array $callback, int $priority = 10, int $acceptedArgs = 1): bool
{
    global $registeredActions;
    $registeredActions[] = array($hookName, $callback, $priority, $acceptedArgs);
    return true;
}

// The private runtime loader starts only on a UTF-8 site (WPHX5207); this
// stub site is one, as wp_install() makes every new site.
function get_option(string $option, $defaultValue = false)
{
    return 'blog_charset' === $option ? 'UTF-8' : $defaultValue;
}

function is_utf8_charset(?string $blogCharset = null): bool
{
    return 'UTF-8' === $blogCharset;
}

ob_start();
require $argv[1];
$unexpectedOutput = (string) ob_get_clean();

echo json_encode(array(
    'actionCount' => count($registeredActions),
    'bridgeLoaded' => class_exists($bridgeClass, false),
    'filterCount' => count($registeredFilters),
    'outputBytes' => strlen($unexpectedOutput),
), JSON_UNESCAPED_SLASHES | JSON_THROW_ON_ERROR), "\n";
