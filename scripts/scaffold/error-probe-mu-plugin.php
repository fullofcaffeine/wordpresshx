<?php
/**
 * Plugin Name: WordPressHx error probe (test only)
 * Description: An ordinary PHP plugin that raises a warning, a notice and a PHP warning when asked.
 */

declare(strict_types=1);

// Test-only must-use plugin of the WordPress lanes, installed as
// wp-content/mu-plugins/wordpresshx-error-probe.php. It stands for any other
// plugin, theme or core code that raises PHP warnings and notices.
// error-probe-wordpress.php drives it. It does nothing unless that driver
// sets WORDPRESSHX_ERROR_PROBE, so the lane's other requests are unchanged.
// It installs no error handler and changes no error setting.

if ('1' !== getenv('WORDPRESSHX_ERROR_PROBE')) {
    return;
}

// Must-use plugins load after wp_debug_mode() and before every regular
// plugin, so this is the level WordPress set for this request.
$GLOBALS['wordpresshx_error_probe_level'] = error_reporting();

// The same request without any regular plugin, for comparison.
if ('1' === getenv('WORDPRESSHX_ERROR_PROBE_NO_PLUGINS')) {
    add_filter('option_active_plugins', '__return_empty_array');
}

/**
 * Raises one PHP error the way ordinary plugin code does. `$label` keeps
 * each message distinct, so PHP's ignore_repeated_errors never drops one.
 */
function wordpresshx_error_probe_raise(string $kind, string $label): void
{
    if ('user-warning' === $kind) {
        trigger_error('wordpresshx probe ' . $label . ': user warning', E_USER_WARNING);
        return;
    }
    if ('user-notice' === $kind) {
        trigger_error('wordpresshx probe ' . $label . ': user notice', E_USER_NOTICE);
        return;
    }
    $values = array();
    // An undefined array key: PHP 8 raises E_WARNING and the read gives null.
    $value = $values[$label];
    unset($value);
}
