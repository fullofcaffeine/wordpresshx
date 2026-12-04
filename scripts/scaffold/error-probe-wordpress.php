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
//   {"entry": "delete-option", "name": <name>}         delete_option, then get_option
//   {"entry": "blocks", "content": <html>}             do_blocks, which renders dynamic blocks
//   {"entry": "notices"}                               the admin notices an administrator sees on a
//                                                      site, a network and a user admin screen
//   {"entry": "deactivate", "plugin": <file>}          deactivate_plugins
//   {"entry": "activate", "plugin": <file>}            activate_plugin, which the Plugins screen and
//                                                      WP-CLI call; the result says whether the plugin
//                                                      stopped its activation with wp_die(), and why
//
// After the entry, the must-use plugin raises an E_USER_WARNING, an
// E_USER_NOTICE and an undefined-array-key warning. For each step the driver
// prints what happened: the entry's result, error_reporting(), the error
// handler in place, the multibyte internal encoding (null without mbstring),
// whether each private runtime's Boot class was loaded, whether each raised
// error let the code continue, what PHP logged and displayed in the step, and
// the WordPressHx diagnostics (WPHX<code> lines) that plugin code wrote to the
// error log in the step. PHP's standard handler writes each reported error to
// error_log (a temporary file here) and, when display_errors is on, to the
// output (captured here). The driver installs no error handler.
//
// After the steps it also prints the constants the private runtime loader
// defines and the autoloaders in place. With WORDPRESSHX_ERROR_PROBE_ADMIN=1
// the request is an admin request: WP_ADMIN is defined before WordPress
// loads, as wp-admin/admin.php does, so is_admin() is true.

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

if ('1' === getenv('WORDPRESSHX_ERROR_PROBE_ADMIN')) {
    define('WP_ADMIN', true);
}

require_once '/var/www/html/wp-load.php';

if (!function_exists('wordpresshx_error_probe_raise') || !isset($GLOBALS['wordpresshx_error_probe_level'])
    || !array_key_exists('wordpresshx_error_probe_plugins_loaded_encoding', $GLOBALS)) {
    fwrite(STDERR, "the error probe must-use plugin is not loaded\n");
    exit(2);
}

/** A callable described by where it is declared: a closure by its file, below wp-content when it is there. */
function wordpresshx_error_probe_callable($callable): string
{
    if ($callable instanceof Closure) {
        $file = (string) (new ReflectionFunction($callable))->getFileName();
        return 'closure in ' . str_replace(WP_CONTENT_DIR . '/', '', $file);
    }
    if (is_array($callable) && 2 === count($callable)) {
        return (is_object($callable[0]) ? get_class($callable[0]) : (string) $callable[0]) . '::' . (string) $callable[1];
    }
    return is_string($callable) ? $callable : gettype($callable);
}

/** The error handler in place; null when PHP's standard handler is in place. */
function wordpresshx_error_probe_handler(): ?string
{
    $current = set_error_handler(static function (): bool {
        return false;
    });
    restore_error_handler();
    return null === $current ? null : wordpresshx_error_probe_callable($current);
}

/** The WordPressHx diagnostics in an error log: the text from "WPHX<code> " on, one per line. */
function wordpresshx_error_probe_diagnostics(string $text): array
{
    $diagnostics = array();
    foreach (preg_split('/\R/', $text) as $line) {
        if (1 === preg_match('/\b(WPHX\d{4} .*)$/', $line, $match)) {
            $diagnostics[] = $match[1];
        }
    }
    return $diagnostics;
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
        case 'delete-option':
            delete_option($step['name']);
            return get_option($step['name']);
        case 'blocks':
            return do_blocks($step['content']);
        case 'notices':
            return wordpresshx_error_probe_notices();
        case 'deactivate':
            deactivate_plugins($step['plugin'], true);
            return is_plugin_active($step['plugin']);
        case 'activate':
            return wordpresshx_error_probe_activate($step['plugin']);
    }
    throw new InvalidArgumentException('unknown entry');
}

/** The multibyte internal encoding in place; null when PHP has no mbstring functions. */
function wordpresshx_error_probe_encoding(): ?string
{
    return function_exists('mb_internal_encoding') ? mb_internal_encoding() : null;
}

/**
 * What the notices of each kind of admin screen print for the installed
 * administrator (user 1). wp-admin/admin-header.php fires admin_notices on a
 * site admin screen, network_admin_notices on a Network Admin screen and
 * user_admin_notices on a user admin screen, then all_admin_notices on each.
 */
function wordpresshx_error_probe_notices(): array
{
    wp_set_current_user(1);
    $notices = array();
    foreach (array('site' => 'admin_notices', 'network' => 'network_admin_notices', 'user' => 'user_admin_notices') as $screen => $hook) {
        ob_start();
        do_action($hook);
        do_action('all_admin_notices');
        $notices[$screen] = (string) ob_get_clean();
    }
    wp_set_current_user(0);
    return $notices;
}

/** Thrown by the wp_die() handler of an activation, so the driver can report the message and go on. */
final class WordPressHxErrorProbeDied extends RuntimeException
{
}

/**
 * Activates a plugin with activate_plugin(), which includes its main file
 * and runs its activation hooks. A plugin may stop its activation with
 * wp_die(); the Plugins screen then shows the message and the plugin stays
 * inactive. The driver replaces only the wp_die() handler, to record the
 * message instead of ending the request.
 */
function wordpresshx_error_probe_activate(string $plugin): array
{
    $handler = static function (): callable {
        return static function ($message): void {
            throw new WordPressHxErrorProbeDied(is_string($message) ? $message : gettype($message));
        };
    };
    $level = ob_get_level();
    $died = null;
    $error = null;
    add_filter('wp_die_handler', $handler);
    try {
        $result = activate_plugin($plugin);
        $error = is_wp_error($result) ? $result->get_error_code() : null;
    } catch (WordPressHxErrorProbeDied $stopped) {
        $died = $stopped->getMessage();
    } finally {
        remove_filter('wp_die_handler', $handler);
        // activate_plugin() buffers the plugin's output; wp_die() left it open.
        while (ob_get_level() > $level) {
            ob_end_clean();
        }
    }
    return array('active' => is_plugin_active($plugin), 'died' => $died, 'error' => $error);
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
    $encoding = wordpresshx_error_probe_encoding();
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
        'diagnostics' => wordpresshx_error_probe_diagnostics($logged),
        'displayed' => wordpresshx_error_probe_errors($displayed),
        'encoding' => $encoding,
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
        'autoloaders' => array_map('wordpresshx_error_probe_callable', spl_autoload_functions()),
        'defined' => array(
            'HAXE_CUSTOM_ERROR_HANDLER' => defined('HAXE_CUSTOM_ERROR_HANDLER'),
            'WORDPRESSHX_PRIVATE_POLYFILLS_V1_SHA256' => defined('WORDPRESSHX_PRIVATE_POLYFILLS_V1_SHA256'),
        ),
        'encodingAtPluginsLoaded' => $GLOBALS['wordpresshx_error_probe_plugins_loaded_encoding'],
        'levelAtLoad' => $GLOBALS['wordpresshx_error_probe_level'],
        'steps' => $steps,
        'wordpressVersion' => get_bloginfo('version'),
        'wpDebug' => WP_DEBUG,
    ),
    JSON_UNESCAPED_SLASHES | JSON_UNESCAPED_UNICODE
), "\n";
