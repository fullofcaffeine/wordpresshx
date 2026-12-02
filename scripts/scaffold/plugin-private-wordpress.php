<?php

declare(strict_types=1);

if ($argc !== 9) {
    fwrite(STDERR, "usage: plugin-private-wordpress.php <first-plugin> <second-plugin> <first-bootstrap> <second-bootstrap> <first-bridge> <second-bridge> <first-private> <second-private>\n");
    exit(2);
}

require '/var/www/html/wp-load.php';

$firstPlugin = $argv[1];
$secondPlugin = $argv[2];
$firstBootstrap = $argv[3];
$secondBootstrap = $argv[4];
$firstBridge = $argv[5];
$secondBridge = $argv[6];
$firstPrivate = $argv[7];
$secondPrivate = $argv[8];
$activePlugins = get_option('active_plugins', array());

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

$acceptedArgs = static function (string $hookName, int $priority, string $className, string $method): ?int {
    global $wp_filter;
    $key = $className . '::' . $method;
    if (!isset($wp_filter[$hookName]->callbacks[$priority][$key])) {
        return null;
    }
    return $wp_filter[$hookName]->callbacks[$priority][$key]['accepted_args'];
};

// Observe the registrations through the same public APIs another plugin would use.
$filteredTitle = apply_filters('the_title', 'seed', 7);
$hooks = array(
    'countInitAction' => has_action('init', array($firstBridge, 'countInit')),
    'countInitAcceptedArgs' => $acceptedArgs('init', 10, $firstBridge, 'countInit'),
    'filterTitleFilter' => has_filter('the_title', array($firstBridge, 'filterTitle')),
    'filterTitleAcceptedArgs' => $acceptedArgs('the_title', 10, $firstBridge, 'filterTitle'),
    'bracketTitleFilter' => has_filter('the_title', array($firstBridge, 'bracketTitle')),
    'bracketTitleAcceptedArgs' => $acceptedArgs('the_title', 5, $firstBridge, 'bracketTitle'),
    'initFired' => did_action('init'),
);
// Loose callers: themes and plugins may pass fewer arguments or null. None of
// these calls may be fatal; core deprecations are swallowed so the JSON stays
// clean, while any error raised from plugin code is recorded.
$wrongCalls = array();
add_action('doing_it_wrong_run', static function ($function, $message, $version) use (&$wrongCalls): void {
    $wrongCalls[] = array('function' => $function, 'message' => $message, 'version' => $version);
}, 10, 3);
add_filter('doing_it_wrong_trigger_error', '__return_false');
$pluginErrors = array();
set_error_handler(static function (int $level, string $message, string $file) use (&$pluginErrors): bool {
    if (strpos($file, '/wp-content/plugins/') !== false) {
        $pluginErrors[] = $level . ' ' . basename($file) . ': ' . $message;
    }
    return true;
});
$loose = array();
$looseCalls = array(
    'oneArgument' => array('seed'),
    'nullPostId' => array('seed', null),
    'nullTitle' => array(null, 7),
);
foreach ($looseCalls as $case => $arguments) {
    $wrongCalls = array();
    try {
        $title = apply_filters('the_title', ...$arguments);
        $loose[$case] = array('title' => $title, 'doingItWrong' => $wrongCalls);
    } catch (\Throwable $error) {
        $loose[$case] = array('error' => get_class($error) . ': ' . $error->getMessage());
    }
}
restore_error_handler();

$removal = array(
    'wrongPriority' => remove_filter('the_title', array($firstBridge, 'bracketTitle'), 10),
    'exactPriority' => remove_filter('the_title', array($firstBridge, 'bracketTitle'), 5),
);
$removal['remainingFilter'] = has_filter('the_title', array($firstBridge, 'bracketTitle'));
$removal['filteredTitle'] = apply_filters('the_title', 'seed', 7);

echo wp_json_encode(array(
    'active' => array(
        $firstPlugin => in_array($firstPlugin, $activePlugins, true),
        $secondPlugin => in_array($secondPlugin, $activePlugins, true),
    ),
    'filteredTitle' => $filteredTitle,
    'hooks' => $hooks,
    'loose' => $loose,
    'pluginErrors' => $pluginErrors,
    'removal' => $removal,
    'firstBooted' => $firstBootstrap::isBooted(),
    'firstPrivateLoaded' => class_exists($firstPrivate, false),
    'firstSignature' => $signature($firstBridge),
    'secondBooted' => $secondBootstrap::isBooted(),
    'secondPrivateLoaded' => class_exists($secondPrivate, false),
    'secondSignature' => $signature($secondBridge),
    'wordpressVersion' => get_bloginfo('version'),
), JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE), "\n";
