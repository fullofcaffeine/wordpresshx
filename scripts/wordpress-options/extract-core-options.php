<?php

declare(strict_types=1);

// Prints, one per line in byte order, every option name that the WordPress
// source tree given as the first argument names literally outside
// wp-content, which holds the bundled plugins and themes:
//
// - the option argument of add_option, update_option, get_option,
//   delete_option, their _site_option and _network_option forms, and
//   register_setting, when it is one quoted string, or a class constant
//   (self::NAME, static::NAME or Class::NAME) that its class declares as one
//   quoted string;
// - the keys of the $defaults array of populate_options() and the names in
//   its $unusedoptions list (wp-admin/includes/schema.php), which WordPress
//   creates on install and deletes on upgrade.
//
// A name built from a variable part ('theme_mods_' . $theme) is not
// printed; PluginPlanRules lists those prefixes and suffixes by hand. On a
// single site, WordPress stores a site or network option as an ordinary
// option, so those names count too. Calls written as methods ($x->get_option)
// or declarations are not WordPress's option functions and are skipped.
// Standard error gets a summary.

if ($argc !== 2 || !is_dir($argv[1])) {
    fwrite(STDERR, "usage: extract-core-options.php <wordpress-root>\n");
    exit(2);
}
$root = rtrim($argv[1], '/');

// Function name => index of its option-name argument.
$functions = array(
    'add_option' => 0,
    'update_option' => 0,
    'get_option' => 0,
    'delete_option' => 0,
    'add_site_option' => 0,
    'update_site_option' => 0,
    'get_site_option' => 0,
    'delete_site_option' => 0,
    'add_network_option' => 1,
    'update_network_option' => 1,
    'get_network_option' => 1,
    'delete_network_option' => 1,
    'register_setting' => 1,
);

/** @param list<mixed> $tokens */
function next_significant(array $tokens, int $index): int
{
    $count = count($tokens);
    for ($i = $index; $i < $count; $i++) {
        if (is_array($tokens[$i]) && in_array($tokens[$i][0], array(T_WHITESPACE, T_COMMENT, T_DOC_COMMENT), true)) {
            continue;
        }
        return $i;
    }
    return $count;
}

/** @param list<mixed> $tokens */
function previous_significant(array $tokens, int $index): int
{
    for ($i = $index; $i >= 0; $i--) {
        if (is_array($tokens[$i]) && in_array($tokens[$i][0], array(T_WHITESPACE, T_COMMENT, T_DOC_COMMENT), true)) {
            continue;
        }
        return $i;
    }
    return -1;
}

/** The literal value of a single-quoted or double-quoted PHP string token without interpolation, or null. */
function literal(string $token): ?string
{
    $quote = $token[0];
    $body = substr($token, 1, -1);
    if ($quote === "'") {
        return str_replace(array("\\'", '\\\\'), array("'", '\\'), $body);
    }
    if ($quote === '"' && strpbrk($body, '\\$') === false) {
        return $body;
    }
    return null;
}

/**
 * The arguments of the call whose "(" is at $open, each as its significant tokens.
 *
 * @param list<mixed> $tokens
 * @return list<list<mixed>>
 */
function call_arguments(array $tokens, int $open): array
{
    $arguments = array(array());
    $depth = 0;
    $count = count($tokens);
    for ($i = $open + 1; $i < $count; $i++) {
        $token = $tokens[$i];
        $text = is_array($token) ? $token[1] : $token;
        if (is_array($token) && in_array($token[0], array(T_WHITESPACE, T_COMMENT, T_DOC_COMMENT), true)) {
            continue;
        }
        if ($text === '(' || $text === '[' || $text === '{' || (is_array($token) && in_array($token[0], array(T_CURLY_OPEN, T_DOLLAR_OPEN_CURLY_BRACES), true))) {
            $depth++;
        } elseif ($text === ')' || $text === ']' || $text === '}') {
            if ($depth === 0) {
                return $arguments;
            }
            $depth--;
        } elseif ($text === ',' && $depth === 0) {
            $arguments[] = array();
            continue;
        }
        $arguments[count($arguments) - 1][] = $token;
    }
    return $arguments;
}

/**
 * The class constants that each file declares as one quoted string, by file
 * and by class: const NAME = 'value';
 *
 * @param list<mixed> $tokens
 * @return array<string, string>
 */
function string_constants(array $tokens): array
{
    $constants = array();
    $count = count($tokens);
    for ($i = 0; $i < $count; $i++) {
        if (!is_array($tokens[$i]) || $tokens[$i][0] !== T_CONST) {
            continue;
        }
        $name = next_significant($tokens, $i + 1);
        $assign = next_significant($tokens, $name + 1);
        $value = next_significant($tokens, $assign + 1);
        $end = next_significant($tokens, $value + 1);
        if (is_array($tokens[$name]) && $tokens[$name][0] === T_STRING && $tokens[$assign] === '='
            && is_array($tokens[$value]) && $tokens[$value][0] === T_CONSTANT_ENCAPSED_STRING && $tokens[$end] === ';') {
            $literal = literal($tokens[$value][1]);
            if ($literal !== null) {
                $constants[$tokens[$name][1]] = $literal;
            }
        }
    }
    return $constants;
}

/**
 * The classes that a file declares.
 *
 * @param list<mixed> $tokens
 * @return list<string>
 */
function declared_classes(array $tokens): array
{
    $classes = array();
    $count = count($tokens);
    for ($i = 0; $i < $count; $i++) {
        if (is_array($tokens[$i]) && in_array($tokens[$i][0], array(T_CLASS, T_INTERFACE, T_TRAIT), true)) {
            $name = next_significant($tokens, $i + 1);
            if ($name < $count && is_array($tokens[$name]) && $tokens[$name][0] === T_STRING) {
                $classes[] = $tokens[$name][1];
            }
        }
    }
    return $classes;
}

$names = array();
$files = 0;
$calls = 0;
$iterator = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS));
$paths = array();
foreach ($iterator as $file) {
    // wp-content holds the bundled plugins and themes, which are not WordPress itself.
    if ($file->isFile() && substr($file->getFilename(), -4) === '.php' && strpos($file->getPathname(), $root . '/wp-content/') !== 0) {
        $paths[] = $file->getPathname();
    }
}
sort($paths, SORT_STRING);
$file_constants = array();
$class_constants = array();
foreach ($paths as $path) {
    $tokens = token_get_all((string) file_get_contents($path));
    $file_constants[$path] = string_constants($tokens);
    foreach (declared_classes($tokens) as $class) {
        $class_constants[strtolower($class)] = $file_constants[$path];
    }
}
foreach ($paths as $path) {
    $files++;
    $tokens = token_get_all((string) file_get_contents($path));
    $count = count($tokens);
    for ($i = 0; $i < $count; $i++) {
        $token = $tokens[$i];
        if (!is_array($token) || $token[0] !== T_STRING) {
            continue;
        }
        $name = strtolower($token[1]);
        if (!array_key_exists($name, $functions)) {
            continue;
        }
        $before = previous_significant($tokens, $i - 1);
        if ($before >= 0 && is_array($tokens[$before]) && in_array($tokens[$before][0], array(T_OBJECT_OPERATOR, T_DOUBLE_COLON, T_FUNCTION, T_NULLSAFE_OBJECT_OPERATOR), true)) {
            continue;
        }
        $open = next_significant($tokens, $i + 1);
        if ($open >= $count || $tokens[$open] !== '(') {
            continue;
        }
        $calls++;
        $arguments = call_arguments($tokens, $open);
        $argument = $arguments[$functions[$name]] ?? array();
        $value = null;
        if (count($argument) === 1 && is_array($argument[0]) && $argument[0][0] === T_CONSTANT_ENCAPSED_STRING) {
            $value = literal($argument[0][1]);
        } elseif (count($argument) === 3 && is_array($argument[0]) && in_array($argument[0][0], array(T_STRING, T_STATIC), true)
            && is_array($argument[1]) && $argument[1][0] === T_DOUBLE_COLON && is_array($argument[2]) && $argument[2][0] === T_STRING) {
            $owner = strtolower($argument[0][1]);
            $constants = $owner === 'self' || $owner === 'static' ? $file_constants[$path] : ($class_constants[$owner] ?? array());
            $value = $constants[$argument[2][1]] ?? null;
        }
        if ($value !== null && $value !== '') {
            $names[$value] = true;
        }
    }
}

// populate_options(): the keys of $defaults and the names in $unusedoptions.
$schema = (string) file_get_contents($root . '/wp-admin/includes/schema.php');
$tokens = token_get_all($schema);
$count = count($tokens);
$inside = false;
$depth = 0;
for ($i = 0; $i < $count; $i++) {
    $token = $tokens[$i];
    if (!$inside) {
        if (is_array($token) && $token[0] === T_FUNCTION) {
            $function = next_significant($tokens, $i + 1);
            if (is_array($tokens[$function]) && $tokens[$function][1] === 'populate_options') {
                $inside = true;
                $depth = 0;
                $i = $function;
            }
        }
        continue;
    }
    $text = is_array($token) ? $token[1] : $token;
    if ($text === '{' || (is_array($token) && in_array($token[0], array(T_CURLY_OPEN, T_DOLLAR_OPEN_CURLY_BRACES), true))) {
        $depth++;
    } elseif ($text === '}') {
        $depth--;
        if ($depth === 0) {
            break;
        }
    }
    if (is_array($token) && $token[0] === T_VARIABLE && in_array($token[1], array('$defaults', '$unusedoptions'), true)) {
        $assign = next_significant($tokens, $i + 1);
        $array = next_significant($tokens, $assign + 1);
        if ($tokens[$assign] !== '=' || !is_array($tokens[$array]) || $tokens[$array][0] !== T_ARRAY) {
            continue;
        }
        $open = next_significant($tokens, $array + 1);
        foreach (call_arguments($tokens, $open) as $element) {
            // A $defaults entry is 'name' => value; an $unusedoptions entry is 'name'.
            if (count($element) >= 1 && is_array($element[0]) && $element[0][0] === T_CONSTANT_ENCAPSED_STRING
                && ($token[1] === '$unusedoptions' ? count($element) === 1 : (isset($element[1]) && is_array($element[1]) && $element[1][0] === T_DOUBLE_ARROW))) {
                $value = literal($element[0][1]);
                if ($value !== null && $value !== '') {
                    $names[$value] = true;
                }
            }
        }
    }
}

$list = array_keys($names);
sort($list, SORT_STRING);
foreach ($list as $option) {
    echo $option, "\n";
}
fwrite(STDERR, sprintf("%d option names from %d option calls in %d PHP files\n", count($list), $calls, $files));
