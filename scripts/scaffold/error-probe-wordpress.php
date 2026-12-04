<?php

declare(strict_types=1);

// Test-only driver of the error probe, run with PHP inside the WordPress
// container with WORDPRESSHX_ERROR_PROBE=1 and the must-use plugin
// error-probe-mu-plugin.php installed:
//
//   error-probe-wordpress.php <plan-json>
//
// The plan is {"bootClasses": [<class>...], "steps": [<step>...]}. Each step
// has a "label" and an "entry" that runs plugin code the way WordPress does:
//
//   {"entry": "load"}                                  nothing more than loading WordPress
//   {"entry": "filter", "hook": <name>, "args": [...]}  apply_filters
//   {"entry": "rest", "route": <route>}                rest_do_request with GET
//   {"entry": "option", "name": <name>, "value": <v>}  update_option, which runs the setting's
//                                                      sanitize callback, then get_option
//   {"entry": "blocks", "content": <html>}             do_blocks, which renders dynamic blocks
//
// After the entry, the must-use plugin raises an E_USER_WARNING, an
// E_USER_NOTICE and an undefined-array-key warning. For each step the driver
// prints what happened: the entry's result, error_reporting(), the error
// handler in place, whether each private runtime's Boot class was loaded,
// whether each raised error let the code continue, and what PHP logged and
// displayed in the step. PHP's standard handler writes each reported error
// to error_log (a temporary file here) and, when display_errors is on, to
// the output (captured here). The driver installs no error handler.

$_SERVER['HTTP_HOST'] = 'wordpresshx.test';
$_SERVER['HTTPS'] = 'off';
$_SERVER['REQUEST_URI'] = '/';
$_SERVER['SERVER_NAME'] = 'wordpresshx.test';
$_SERVER['SERVER_PORT'] = '80';
$_SERVER['SERVER_PROTOCOL'] = 'HTTP/1.1';

if ($argc !== 2 || '1' !== getenv('WORDPRESSHX_ERROR_PROBE')) {
    fwrite(STDERR, "usage: WORDPRESSHX_ERROR_PROBE=1 error-probe-wordpress.php <plan-json>\n");
    exit(2);
}
$plan = json_decode($argv[1], true, 16, JSON_THROW_ON_ERROR);

require_once '/var/www/html/wp-load.php';

if (!function_exists('wordpresshx_error_probe_raise') || !isset($GLOBALS['wordpresshx_error_probe_level'])) {
    fwrite(STDERR, "the error probe must-use plugin is not loaded\n");
    exit(2);
}

/** The error handler in place, described by where it is declared; null when PHP's standard handler is in place. */
function wordpresshx_error_probe_handler(): ?string
{
    $current = set_error_handler(static function (): bool {
        return false;
    });
    restore_error_handler();
    if (null === $current) {
        return null;
    }
    if ($current instanceof Closure) {
        $file = (string) (new ReflectionFunction($current))->getFileName();
        return 'closure in ' . str_replace(WP_CONTENT_DIR . '/', '', $file);
    }
    return is_string($current) ? $current : gettype($current);
}

/**
 * "<Type>: <message> (<file>)" for each error PHP logged or displayed, from
 * PHP's own format: "PHP Warning:  <message> in <path> on line <n>" in the
 * log, "Warning: <message> in <path> on line <n>" in the output.
 */
function wordpresshx_error_probe_errors(string $text): array
{
    $errors = array();
    foreach (preg_split('/\R/', $text) as $line) {
        if (1 === preg_match('/(?:PHP )?(Warning|Notice|Deprecated|Fatal error):\s+(.*) in (\S+) on line \d+$/', $line, $match)) {
            $errors[] = $match[1] . ': ' . $match[2] . ' (' . basename($match[3]) . ')';
        }
    }
    return $errors;
}

function wordpresshx_error_probe_entry(array $step)
{
    switch ($step['entry']) {
        case 'load':
            return null;
        case 'filter':
            return apply_filters($step['hook'], ...$step['args']);
        case 'rest':
            $response = rest_do_request(new WP_REST_Request('GET', $step['route']));
            return array('status' => $response->get_status(), 'data' => $response->get_data());
        case 'option':
            update_option($step['name'], $step['value']);
            return get_option($step['name']);
        case 'blocks':
            return do_blocks($step['content']);
    }
    throw new InvalidArgumentException('unknown entry');
}

$steps = array();
foreach ($plan['steps'] as $step) {
    $log = (string) tempnam(sys_get_temp_dir(), 'wordpresshx-error-probe-');
    $previous_log = ini_set('error_log', $log);
    ob_start();
    $result = null;
    $threw = null;
    try {
        $result = wordpresshx_error_probe_entry($step);
    } catch (Throwable $error) {
        $threw = get_class($error) . ': ' . $error->getMessage();
    }
    $level = error_reporting();
    $handler = wordpresshx_error_probe_handler();
    $raised = array();
    foreach (array('user-warning', 'user-notice', 'undefined-key') as $kind) {
        try {
            wordpresshx_error_probe_raise($kind, $step['label']);
            $raised[$kind] = 'continued';
        } catch (Throwable $error) {
            $raised[$kind] = get_class($error) . ': ' . $error->getMessage();
        }
    }
    $displayed = (string) ob_get_clean();
    ini_set('error_log', false === $previous_log ? '' : $previous_log);
    $logged = (string) file_get_contents($log);
    unlink($log);
    $booted = array();
    foreach ($plan['bootClasses'] as $boot_class) {
        $booted[$boot_class] = class_exists($boot_class, false);
    }
    $steps[$step['label']] = array(
        'booted' => $booted,
        'displayed' => wordpresshx_error_probe_errors($displayed),
        'handler' => $handler,
        'level' => $level,
        'logged' => wordpresshx_error_probe_errors($logged),
        'raised' => $raised,
        'result' => $result,
        'threw' => $threw,
    );
}

echo wp_json_encode(
    array(
        'activePlugins' => array_values((array) get_option('active_plugins', array())),
        'levelAtLoad' => $GLOBALS['wordpresshx_error_probe_level'],
        'steps' => $steps,
        'wordpressVersion' => get_bloginfo('version'),
        'wpDebug' => WP_DEBUG,
    ),
    JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE
), "\n";
