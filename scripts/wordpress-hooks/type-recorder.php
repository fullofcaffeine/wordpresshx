<?php
/*
 * Plugin Name: WordPressHx core hook type recorder (test only)
 *
 * A must-use plugin for the WordPress 7.0 test site of
 * scripts/wordpress-hooks/test-wordpress.py. It reads the generated
 * CoreHooks contracts from /opt/wordpresshx/core-contracts.json and adds one
 * recording callback to each contract's hook three times: at the earliest
 * priority, where it sees what the caller passed; at priority 10 after core's
 * own callbacks, where a plugin callback at the default priority would see
 * the filtered value; and at priority 100 (Priority.Late), after the core
 * callbacks between them. Each callback takes every argument the hook passes and
 * returns a filter's value unchanged. At the end of the request it appends
 * one JSON line to /tmp/wordpresshx-type-record.jsonl: per hook, the number
 * of calls, and every contract position where an argument was missing or had
 * another type than the contract declares, with its PHP type and the call
 * site. An argument has a contract's type when the generated hook adapter
 * accepts it (wordpresshx_type_recorder_matches). It also answers every
 * outgoing HTTP request with an empty response.
 */

declare(strict_types=1);

// Every outgoing request gets an empty answer, so admin screens neither wait
// for WordPress.org nor print warnings about a failed request.
add_filter(
    'pre_http_request',
    static function (): array {
        return array('headers' => array(), 'body' => '', 'response' => array('code' => 200, 'message' => 'OK'), 'cookies' => array(), 'filename' => null);
    },
    PHP_INT_MAX
);

$wordpresshx_contracts = json_decode((string) file_get_contents('/opt/wordpresshx/core-contracts.json'), true);
$wordpresshx_record = array();

/** Where the hook was fired: the first frame outside wp-includes/plugin.php and class-wp-hook.php. */
function wordpresshx_type_recorder_site(): string
{
    foreach (debug_backtrace(DEBUG_BACKTRACE_IGNORE_ARGS) as $frame) {
        $file = $frame['file'] ?? '';
        if ($file !== '' && $file !== __FILE__ && !str_ends_with($file, '/wp-includes/plugin.php') && !str_ends_with($file, '/wp-includes/class-wp-hook.php')) {
            return str_replace(ABSPATH, '', $file) . ':' . ($frame['line'] ?? 0);
        }
    }
    return 'unknown';
}

/**
 * Whether a hook argument has a contract's type, by the rule of the generated
 * hook adapter (PluginHookAdapter.typeCheck and hookIntCheck): an Int is an
 * int, or the canonical decimal string of one, such as '5' but not '007',
 * within -2147483648..2147483647.
 *
 * @param mixed $value
 */
function wordpresshx_type_recorder_matches(string $type, $value): bool
{
    switch ($type) {
        case 'String':
            return is_string($value);
        case 'Int':
            return (is_int($value) || (is_string($value) && (string) (int) $value === $value))
                && (int) $value >= -2147483648 && (int) $value <= 2147483647;
        case 'Bool':
            return is_bool($value);
        default:
            return true;
    }
}

foreach ($wordpresshx_contracts as $hook => $contract) {
    foreach (array(PHP_INT_MIN => 'caller', 10 => 'priority 10', 100 => 'priority 100') as $priority => $stage) {
        add_filter(
            $hook,
            static function (...$arguments) use ($hook, $contract, $stage, &$wordpresshx_record) {
                $entry = &$wordpresshx_record[$hook];
                $entry['calls'] = ($entry['calls'] ?? 0) + ($stage === 'caller' ? 1 : 0);
                foreach ($contract['types'] as $position => $type) {
                    if (!array_key_exists($position, $arguments)) {
                        $observed = 'missing';
                    } else {
                        $value = $arguments[$position];
                        if (wordpresshx_type_recorder_matches($type, $value)) {
                            continue;
                        }
                        $observed = gettype($value) . (is_scalar($value) ? '(' . substr(var_export($value, true), 0, 40) . ')' : '');
                    }
                    $key = $position . "\t" . $stage . "\t" . $observed;
                    if (!isset($entry['mismatches'][$key])) {
                        $entry['mismatches'][$key] = wordpresshx_type_recorder_site();
                    }
                }
                return $arguments[0] ?? null;
            },
            $priority,
            99
        );
    }
}

register_shutdown_function(static function () use (&$wordpresshx_record): void {
    $request = PHP_SAPI === 'cli' ? 'cli ' . implode(' ', array_slice($GLOBALS['argv'] ?? array(), 1, 1)) : ($_SERVER['REQUEST_METHOD'] ?? '') . ' ' . ($_SERVER['REQUEST_URI'] ?? '');
    file_put_contents(
        '/tmp/wordpresshx-type-record.jsonl',
        json_encode(array('request' => $request, 'hooks' => $wordpresshx_record), JSON_UNESCAPED_SLASHES | JSON_PARTIAL_OUTPUT_ON_ERROR) . "\n",
        FILE_APPEND | LOCK_EX
    );
});
