<?php

declare(strict_types=1);

if ($argc !== 8) {
    fwrite(STDERR, "usage: plugin-private-caller.php <first-root> <second-root> <first-bridge> <second-bridge> <first-private> <second-private> <expected>\n");
    exit(2);
}

$firstRoot = $argv[1];
$secondRoot = $argv[2];
$firstBridge = $argv[3];
$secondBridge = $argv[4];
$firstPrivate = $argv[5];
$secondPrivate = $argv[6];
$expected = $argv[7];
$classPattern = '/^[A-Za-z_][A-Za-z0-9_]*(?:\\\\[A-Za-z_][A-Za-z0-9_]*)+$/';
if (!is_file($firstRoot) || !is_file($secondRoot)) {
    fwrite(STDERR, "private plugin roots must be files\n");
    exit(2);
}
foreach (array($firstBridge, $secondBridge, $firstPrivate, $secondPrivate) as $className) {
    if (!preg_match($classPattern, $className)) {
        fwrite(STDERR, "private plugin class identity is invalid\n");
        exit(2);
    }
}

define('ABSPATH', __DIR__ . '/fixture-wordpress/');
// WordPress loads this file, which declares str_starts_with() before PHP 8, before any plugin.
require ABSPATH . 'wp-includes/compat.php';
$registeredFilters = array();
$registeredActions = array();

function add_filter(string $hookName, array $callback, int $priority = 10, int $acceptedArgs = 1): bool
{
    global $registeredFilters;
    $registeredFilters[] = array(
        'hook' => $hookName,
        'callback' => $callback,
        'priority' => $priority,
        'acceptedArgs' => $acceptedArgs,
    );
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

// This stub is not WordPress: it ignores priorities and never fires init, so it
// only calls the registered filterTitle adapters, in registration order.
function apply_private_title_filters(string $title, int $postId): string
{
    global $registeredFilters;
    foreach ($registeredFilters as $registration) {
        if ($registration['hook'] === 'the_title' && $registration['callback'][1] === 'filterTitle') {
            $title = (string) call_user_func($registration['callback'], $title, $postId);
        }
    }
    return $title;
}

$signature = static function (string $className): array {
    $method = new ReflectionMethod($className, 'filterTitle');
    $parameters = array();
    foreach ($method->getParameters() as $parameter) {
        $type = $parameter->getType();
        $parameters[] = $type === null ? null : (string) $type;
    }
    $returnType = $method->getReturnType();
    return array(
        'parameters' => $parameters,
        'return' => $returnType === null ? null : (string) $returnType,
    );
};

ob_start();
$variablesBefore = null;
$variablesBefore = array_keys(get_defined_vars());
require $firstRoot;
require $firstRoot;
require $secondRoot;
// WordPress loads a plugin among its own global variables: a plugin must leave none there.
$leftVariables = array_values(array_diff(array_keys(get_defined_vars()), $variablesBefore));
$unexpectedOutput = (string) ob_get_clean();
$filteredTitle = apply_private_title_filters('seed', 7);

echo json_encode(array(
    'actionCount' => count($registeredActions),
    'expectedMatched' => $filteredTitle === $expected,
    'filterCount' => count($registeredFilters),
    'filteredTitle' => $filteredTitle,
    'firstPrivateLoaded' => class_exists($firstPrivate, false),
    'firstSignature' => $signature($firstBridge),
    'leftVariables' => $leftVariables,
    'outputBytes' => strlen($unexpectedOutput),
    'prefixesDistinct' => strstr($firstPrivate, '\\typed\\', true) !== strstr($secondPrivate, '\\typed\\', true),
    'secondPrivateLoaded' => class_exists($secondPrivate, false),
    'secondSignature' => $signature($secondBridge),
), JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE | JSON_THROW_ON_ERROR), "\n";
