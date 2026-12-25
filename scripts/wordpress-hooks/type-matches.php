<?php

declare(strict_types=1);

// The type rule of the core hook type recorder (type-recorder.php), in a file
// of its own so that packages/cli/scripts/test-project-api.py can run it on
// the same edge values as the generated hook adapter, on PHP 7.4 and 8.4.

/**
 * Whether a hook argument has a contract's type, by the rule of the generated
 * hook adapter (PluginHookAdapter.typeCheck and hookIntCheck): an Int is an
 * int, or the canonical decimal string of one, such as '5' but not '007',
 * within -2147483648..2147483647; and a HookPost is a WP_Post whose ID, as an
 * int, is from 1 to 2147483647.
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
        case 'HookPost':
            return $value instanceof WP_Post && (int) $value->ID >= 1 && (int) $value->ID <= 2147483647;
        default:
            return true;
    }
}
