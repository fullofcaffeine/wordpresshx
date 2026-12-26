<?php

/*
 * Write packages/cli/project-api/wordpresshx/CoreHooks.hx from WordPress
 * source: one typed hook contract per core action and filter whose docblock
 * types allow one.
 *
 *   php extract-core-hooks.php <wordpress-root> <overrides.json>
 *
 * The Haxe module goes to standard output, unformatted; a summary goes to
 * standard error. generate.sh runs this inside the pinned WordPress 7.0
 * image, checks the source tree first, and formats the result.
 *
 * It reads every PHP file outside wp-content/ with PHP's own tokenizer and
 * finds the calls of do_action, apply_filters, their _ref_array forms and
 * their _deprecated forms. For each call it keeps the docblock just before
 * the statement (none when another statement, a block, inline HTML or
 * another hook call comes between) and the number of hook arguments.
 *
 * The contract of a hook is the longest prefix of its documented parameters
 * that every core caller passes and whose types are exactly string, int or
 * bool (or integer, boolean), or WP_Post, which a callback takes as a
 * HookPost. It stops at the first other type, so a contract
 * never claims more than the docblock says. A filter whose first parameter
 * cannot be typed, or is a WP_Post, gets no contract. Nor does a hook with a dynamic name, a
 * name outside a-z, 0-9 and _, no docblock with @since, a docblock that says
 * @deprecated or @access private, a do_*_deprecated call, or calls only in a
 * deprecated.php file. The dynamic names are listed as patterns, with * for
 * each part that WordPress fills in, and so are the names with a character
 * outside a-z, 0-9 and _: a plugin cannot declare them. overrides.json lists the five hooks that Hooks reviews
 * by hand, which become aliases, and can only remove or shorten a contract,
 * each time with the evidence from the source; an entry that changes nothing
 * fails the run.
 */

declare(strict_types=1);

const HOOK_FUNCTIONS = array(
	'do_action' => array('action', false, false),
	'apply_filters' => array('filter', false, false),
	'do_action_ref_array' => array('action', true, false),
	'apply_filters_ref_array' => array('filter', true, false),
	'do_action_deprecated' => array('action', true, true),
	'apply_filters_deprecated' => array('filter', true, true),
);

// The adapter's value types: a docblock type maps only when it is exactly one of these.
const SCALAR_TYPES = array(
	'string' => 'String',
	'int' => 'Int',
	'integer' => 'Int',
	'bool' => 'Bool',
	'boolean' => 'Bool',
);

// The one class that a callback takes, where the docblock names exactly it; never as a filtered value, which a callback returns.
const POST_TYPE = 'WP_Post';

const HAXE_KEYWORDS = array(
	'abstract', 'break', 'case', 'cast', 'catch', 'class', 'continue', 'default', 'do', 'dynamic', 'else', 'enum', 'extends',
	'extern', 'false', 'final', 'for', 'function', 'if', 'implements', 'import', 'in', 'inline', 'interface', 'macro', 'new',
	'null', 'operator', 'overload', 'override', 'package', 'private', 'public', 'return', 'static', 'switch', 'this', 'throw',
	'true', 'try', 'typedef', 'untyped', 'using', 'var', 'while',
);

// The repository's weak-type guard rejects these words in any Haxe line.
const GUARDED_WORDS = '/\b(?:Dynamic|Any|cast|Reflect|untyped)\b/';

function fail(string $message): void
{
	fwrite(STDERR, "extract-core-hooks: {$message}\n");
	exit(1);
}

if ($argc !== 3) {
	fwrite(STDERR, "usage: extract-core-hooks.php <wordpress-root> <overrides.json>\n");
	exit(2);
}
$root = rtrim($argv[1], '/');
if (!is_file("{$root}/wp-includes/plugin.php")) {
	fail("{$root} is not a WordPress root");
}
$overrides = read_overrides($argv[2]);

/** @return array{reviewed: list<string>, omit: array<string, string>, narrow: array<string, array{keep: int, reason: string}>} */
function read_overrides(string $path): array
{
	try {
		$document = json_decode((string) file_get_contents($path), true, 8, JSON_THROW_ON_ERROR);
	} catch (JsonException $error) {
		fail("{$path} is not JSON: {$error->getMessage()}");
	}
	if (!is_array($document) || array_keys($document) !== array('reviewed', 'omit', 'narrow')) {
		fail("{$path} must be an object with exactly the keys reviewed, omit and narrow");
	}
	$reviewed = $document['reviewed'];
	if (!is_array($reviewed) || !array_is_list($reviewed)) {
		fail('reviewed must be a list of hook names');
	}
	foreach ($reviewed as $name) {
		if (!is_string($name)) {
			fail('reviewed must be a list of hook names');
		}
	}
	$omit = array();
	if (!is_array($document['omit']) || !array_is_list($document['omit'])) {
		fail('omit must be a list');
	}
	foreach ($document['omit'] as $entry) {
		if (!is_array($entry) || array_keys($entry) !== array('hook', 'reason') || !is_string($entry['hook'])
			|| !is_string($entry['reason']) || $entry['reason'] === '') {
			fail('each omit entry must be {"hook": name, "reason": why the hook gets no contract}');
		}
		if (isset($omit[$entry['hook']]) || in_array($entry['hook'], $reviewed, true)) {
			fail("override for {$entry['hook']} is listed twice");
		}
		$omit[$entry['hook']] = $entry['reason'];
	}
	$narrow = array();
	if (!is_array($document['narrow']) || !array_is_list($document['narrow'])) {
		fail('narrow must be a list');
	}
	foreach ($document['narrow'] as $entry) {
		if (!is_array($entry) || array_keys($entry) !== array('hook', 'keep', 'reason')
			|| !is_string($entry['hook']) || !is_int($entry['keep']) || $entry['keep'] < 0
			|| !is_string($entry['reason']) || $entry['reason'] === '') {
			fail('each narrow entry must be {"hook": name, "keep": arguments kept (0 or more), "reason": evidence}');
		}
		if (isset($narrow[$entry['hook']]) || isset($omit[$entry['hook']]) || in_array($entry['hook'], $reviewed, true)) {
			fail("override for {$entry['hook']} is listed twice");
		}
		$narrow[$entry['hook']] = array('keep' => $entry['keep'], 'reason' => $entry['reason']);
	}
	return array('reviewed' => $reviewed, 'omit' => $omit, 'narrow' => $narrow);
}

/** @return list<string> PHP files outside wp-content/, relative to the root, in byte order. */
function php_files(string $root): array
{
	$paths = array();
	$files = new RecursiveIteratorIterator(new RecursiveDirectoryIterator($root, FilesystemIterator::SKIP_DOTS));
	foreach ($files as $file) {
		$path = substr($file->getPathname(), strlen($root) + 1);
		if (substr($path, -4) === '.php' && strpos($path, 'wp-content/') !== 0) {
			$paths[] = $path;
		}
	}
	sort($paths, SORT_STRING);
	return $paths;
}

/** @param array<int, array{0: int, 1: string, 2: int}|string> $tokens */
function token_text($token): string
{
	return is_array($token) ? $token[1] : $token;
}

function is_trivia($token): bool
{
	return is_array($token) && in_array($token[0], array(T_WHITESPACE, T_COMMENT, T_DOC_COMMENT), true);
}

function significant(array $tokens, int $index, int $step): int
{
	for ($at = $index + $step; $at >= 0 && $at < count($tokens); $at += $step) {
		if (!is_trivia($tokens[$at])) {
			return $at;
		}
	}
	return -1;
}

/** The lowercase hook function a token names, or null. */
function hook_function($token): ?string
{
	if (!is_array($token) || !in_array($token[0], array(T_STRING, T_NAME_FULLY_QUALIFIED), true)) {
		return null;
	}
	$name = ltrim($token[1], '\\');
	return isset(HOOK_FUNCTIONS[$name]) ? $name : null;
}

function is_hook_call(array $tokens, int $index): bool
{
	if (hook_function($tokens[$index]) === null) {
		return false;
	}
	$previous = significant($tokens, $index, -1);
	if ($previous >= 0 && is_array($tokens[$previous])
		&& in_array($tokens[$previous][0], array(T_OBJECT_OPERATOR, T_NULLSAFE_OBJECT_OPERATOR, T_DOUBLE_COLON, T_FUNCTION, T_NEW), true)) {
		return false;
	}
	$open = significant($tokens, $index, 1);
	return $open >= 0 && $tokens[$open] === '(';
}

/**
 * The top-level elements between the bracket at $open and its partner, each
 * as its tokens without leading or trailing trivia; a trailing comma adds none.
 *
 * @return list<list<mixed>>
 */
function elements(array $tokens, int $open): array
{
	$depth = 0;
	$elements = array();
	$current = array();
	for ($at = $open + 1; $at < count($tokens); $at++) {
		$token = $tokens[$at];
		$text = token_text($token);
		if ($text === '(' || $text === '[' || $text === '{'
			|| (is_array($token) && in_array($token[0], array(T_CURLY_OPEN, T_DOLLAR_OPEN_CURLY_BRACES), true))) {
			$depth++;
		} elseif ($text === ')' || $text === ']' || $text === '}') {
			if ($depth === 0) {
				$elements[] = $current;
				break;
			}
			$depth--;
		} elseif ($text === ',' && $depth === 0) {
			$elements[] = $current;
			$current = array();
			continue;
		}
		$current[] = $token;
	}
	$trimmed = array();
	foreach ($elements as $element) {
		$element = array_values(array_filter($element, static fn ($token): bool => !is_trivia($token)));
		if ($element !== array()) {
			$trimmed[] = $element;
		}
	}
	return $trimmed;
}

/** How many arguments a list passes, or null when a spread makes it unknown. */
function counted(array $elements): ?int
{
	foreach ($elements as $element) {
		if (is_array($element[0]) && $element[0][0] === T_ELLIPSIS) {
			return null;
		}
	}
	return count($elements);
}

/** The number of hook arguments that the array literal $element passes, or null when it is not one. */
function array_literal_count(array $element): ?int
{
	if (is_array($element[0]) && $element[0][0] === T_ARRAY && ($element[1] ?? null) === '(') {
		return counted(elements($element, 1));
	}
	if ($element[0] === '[' && end($element) === ']') {
		return counted(elements($element, 0));
	}
	return null;
}

/** The docblock that documents the statement holding the call at $index, or null. */
function docblock(array $tokens, int $index): ?string
{
	for ($at = $index - 1; $at >= 0; $at--) {
		$token = $tokens[$at];
		if (is_array($token) && $token[0] === T_DOC_COMMENT) {
			return $token[1];
		}
		$text = token_text($token);
		if ($text === ';' || $text === '{' || $text === '}' || (is_array($token) && $token[0] === T_INLINE_HTML)) {
			return null;
		}
		// A docblock before an earlier hook call of the same statement documents that call.
		if (is_hook_call($tokens, $at)) {
			return null;
		}
	}
	return null;
}

/**
 * The summary, @param tags and flags of a docblock.
 *
 * @return array{summary: string, params: list<array{type: string, name: ?string, variadic: bool}>, canonical: bool, deprecated: bool, private: bool}
 */
function parse_docblock(string $doc): array
{
	$body = preg_replace(array('#^/\*\*#', '#\*/$#'), '', trim($doc));
	$lines = array_map(static fn (string $line): string => rtrim((string) preg_replace('/^\s*\* ?/', '', $line)), explode("\n", (string) $body));
	$description = array();
	$tags = array();
	foreach ($lines as $line) {
		if (preg_match('/^\s*@(\w+)\s*(.*)$/', $line, $match)) {
			$tags[] = array($match[1], $match[2]);
		} elseif ($tags === array()) {
			$description[] = $line;
		}
	}
	$paragraphs = preg_split('/\n\s*\n/', trim(implode("\n", $description)));
	$summary = trim((string) preg_replace('/\s+/', ' ', $paragraphs[0] ?? ''));
	$params = array();
	$names = array_column($tags, 0);
	foreach ($tags as [$tag, $rest]) {
		if ($tag !== 'param') {
			continue;
		}
		$rest = trim($rest);
		$depth = 0;
		$end = 0;
		for (; $end < strlen($rest); $end++) {
			$character = $rest[$end];
			if (strpos('<{(', $character) !== false) {
				$depth++;
			} elseif (strpos('>})', $character) !== false) {
				$depth--;
			} elseif (ctype_space($character) && $depth === 0) {
				break;
			}
		}
		$type = substr($rest, 0, $end);
		$variable = preg_match('/^(&)?(\.\.\.)?\$(\w+)/', ltrim(substr($rest, $end)), $match) ? $match : null;
		if (strpos($type, '$') === 0) {
			$type = '';
		}
		$params[] = array('type' => $type, 'name' => $variable === null ? null : $variable[3], 'variadic' => $variable !== null && $variable[2] !== '');
	}
	$documentedElsewhere = preg_match('/^This (?:filter|action|hook) is documented in/i', $summary) === 1;
	return array(
		'summary' => $summary,
		'params' => $params,
		'canonical' => in_array('since', $names, true) && !$documentedElsewhere && !in_array('ignore', $names, true),
		'deprecated' => in_array('deprecated', $names, true),
		'private' => (bool) array_filter($tags, static fn (array $tag): bool => $tag[0] === 'access' && trim($tag[1]) === 'private'),
	);
}

/** A dynamic hook name with * for each part that is not a literal: "save_post_{$type}" and 'save_post_' . $type give save_post_*. */
function name_pattern(array $tokens): string
{
	$pattern = '';
	$depth = 0;
	foreach ($tokens as $token) {
		$text = token_text($token);
		$opens = in_array($text, array('(', '[', '{', '${'), true);
		if (in_array($text, array(')', ']', '}'), true)) {
			$depth--;
		} elseif ($depth === 0 && ($text === '"' || $text === '.')) {
			continue;
		} elseif ($depth === 0 && is_array($token) && $token[0] === T_ENCAPSED_AND_WHITESPACE) {
			$pattern .= $text;
			continue;
		} elseif ($depth === 0 && is_array($token) && $token[0] === T_CONSTANT_ENCAPSED_STRING) {
			$pattern .= substr($text, 1, -1);
			continue;
		}
		$depth += $opens ? 1 : 0;
		$pattern .= '*';
	}
	return (string) preg_replace('/\*+/', '*', $pattern);
}

/** Every hook call in the tree: [name or null for a dynamic name, its pattern then, kind, function, file, line, argument count, docblock]. */
function hook_calls(string $root): array
{
	$calls = array();
	foreach (php_files($root) as $path) {
		$tokens = token_get_all((string) file_get_contents("{$root}/{$path}"));
		foreach ($tokens as $index => $token) {
			if (!is_hook_call($tokens, $index)) {
				continue;
			}
			$function = (string) hook_function($token);
			[$kind, $listed, $deprecated] = HOOK_FUNCTIONS[$function];
			$arguments = elements($tokens, significant($tokens, $index, 1));
			$first = $arguments[0] ?? array();
			$name = null;
			if (count($first) === 1 && is_array($first[0]) && $first[0][0] === T_CONSTANT_ENCAPSED_STRING) {
				$literal = substr($first[0][1], 1, -1);
				$name = strpbrk($literal, '\\$') === false ? $literal : null;
			}
			if ($listed) {
				$count = isset($arguments[1]) ? array_literal_count($arguments[1]) : 0;
			} else {
				$count = counted(array_slice($arguments, 1));
			}
			$calls[] = array(
				'name' => $name,
				'pattern' => $name === null ? name_pattern($first) : null,
				'kind' => $kind,
				'function' => $function,
				'deprecated' => $deprecated,
				'file' => $path,
				'line' => $token[2],
				'count' => $count,
				'doc' => docblock($tokens, $index),
			);
		}
	}
	return $calls;
}

function camel_case(string $name): string
{
	$lead = strlen($name) - strlen(ltrim($name, '_'));
	$parts = explode('_', substr($name, $lead));
	$result = str_repeat('_', $lead) . array_shift($parts);
	foreach ($parts as $part) {
		$result .= ucfirst($part);
	}
	return $result;
}

function argument_name(string $variable): string
{
	$name = camel_case($variable);
	return in_array($name, HAXE_KEYWORDS, true) ? $name . 'Value' : $name;
}

/** A class or object type. */
function is_object_type(string $type): bool
{
	return preg_match('/^\\\\?[A-Z][A-Za-z0-9_]*(?:\\\\[A-Za-z0-9_]+)*$/', $type) === 1 || $type === 'object';
}

/** "Left out: `$post` (`WP_Post`) and the arguments after it." for the parameter at $position. */
function left_out(array $params, int $position): string
{
	$param = $params[$position];
	$type = $param['type'] === '' ? 'no type' : "`{$param['type']}`";
	$after = $position + 1 < count($params) ? ' and the arguments after it' : '';
	return 'Left out: `$' . ($param['name'] ?? '?') . "` ({$type}){$after}.";
}

/**
 * Whether a value of this documented type is never a String, Int or Bool: an
 * array, an object, a callable, a resource or null, alone or in a union of
 * such types. A union with string, int, bool, true, false, float or mixed may
 * match, and so may an undocumented type.
 */
function never_matches(string $type): bool
{
	if ($type === '') {
		return false;
	}
	$members = array();
	$depth = 0;
	$current = '';
	foreach (str_split(ltrim($type, '?')) as $character) {
		if (strpos('<{(', $character) !== false) {
			$depth++;
		} elseif (strpos('>})', $character) !== false) {
			$depth--;
		} elseif ($character === '|' && $depth === 0) {
			$members[] = $current;
			$current = '';
			continue;
		}
		$current .= $character;
	}
	$members[] = $current;
	foreach ($members as $member) {
		if (in_array(strtolower(trim($member)), array('string', 'int', 'integer', 'bool', 'boolean', 'true', 'false', 'float', 'mixed', 'numeric', 'scalar'), true)) {
			return false;
		}
	}
	return true;
}

/** The group of a documented type that has no Haxe type here, for the list of filters without a contract. */
function type_group(string $type): string
{
	if ($type === '') {
		return 'no type';
	}
	if (strpbrk($type, '|?') !== false) {
		return 'a union or nullable type, such as `string|false`';
	}
	if (substr($type, -2) === '[]' || strpos($type, 'array') === 0) {
		return 'an array, such as `array` or `string[]`';
	}
	if (is_object_type($type) || $type === 'stdClass') {
		return 'an object, such as `WP_Post`';
	}
	return "`{$type}`";
}

$calls = hook_calls($root);
$byName = array();
$dynamic = 0;
$dynamicHooks = array();
foreach ($calls as $call) {
	if ($call['name'] === null) {
		$dynamic++;
		// A name that starts with the filled part fits names of any plugin, and a hook reference takes only this alphabet.
		if (preg_match('/^[a-z0-9_\/.-]+\*[a-z0-9_\/.*-]*$/', $call['pattern']) === 1) {
			$dynamicHooks[$call['pattern']] = true;
		}
	} else {
		$byName[$call['name']][] = $call;
	}
}
ksort($byName, SORT_STRING);
ksort($dynamicHooks, SORT_STRING);

foreach (array_merge($overrides['reviewed'], array_keys($overrides['omit']), array_keys($overrides['narrow'])) as $name) {
	if (!isset($byName[$name])) {
		fail("override names {$name}, which WordPress does not fire with a literal name");
	}
}

$fields = array();
$withoutContract = array('filter' => array(), 'action' => array());
// Filters that cannot be declared at all, by name, with the reason.
$refusedFilters = array();
// Filters whose contract the override list removes, by name, with its reason.
$overriddenFilters = array();
$outsideAlphabet = array();
$tally = array();
$usedOverrides = array();

foreach ($byName as $name => $sites) {
	$kinds = array_values(array_unique(array_column($sites, 'kind')));
	$kind = $kinds[0];
	$omit = static function (string $reason) use (&$withoutContract, &$tally, $name, $kinds): void {
		// A hook fired both ways has no one kind for Hook.declareAction or Hook.declareFilter to keep.
		if (count($kinds) === 1) {
			$withoutContract[$kinds[0]][$reason][] = $name;
		}
		$tally['without contract: ' . $reason] = ($tally['without contract: ' . $reason] ?? 0) + 1;
	};
	if (preg_match('/^[a-z0-9_]+$/', $name) !== 1) {
		$outsideAlphabet[] = $name;
		$tally['name outside a-z, 0-9 and _'] = ($tally['name outside a-z, 0-9 and _'] ?? 0) + 1;
		continue;
	}
	if (in_array($name, $overrides['reviewed'], true)) {
		$fields[camel_case($name)] = array('alias' => true, 'name' => $name);
		$tally['reviewed in Hooks'] = ($tally['reviewed in Hooks'] ?? 0) + 1;
		continue;
	}
	if (count($kinds) !== 1) {
		$omit('fired both as an action and as a filter');
		continue;
	}
	if (array_filter($sites, static fn (array $site): bool => $site['deprecated'])) {
		$omit('fired with do_action_deprecated or apply_filters_deprecated');
		continue;
	}
	// wp-includes/deprecated.php, ms-deprecated.php, pluggable-deprecated.php and
	// wp-admin/includes/deprecated.php hold functions that WordPress keeps only
	// for old callers.
	if (!array_filter($sites, static fn (array $site): bool => preg_match('#(?:^|/)(?:[a-z]+-)?deprecated\.php$#', $site['file']) !== 1)) {
		$omit('fired only from the deprecated functions in a deprecated.php file');
		continue;
	}
	$documented = array();
	foreach ($sites as $site) {
		if ($site['doc'] !== null) {
			$doc = parse_docblock($site['doc']);
			if ($doc['canonical']) {
				$documented[] = $doc + array('site' => $site);
			}
		}
	}
	if ($documented === array()) {
		$omit('no docblock with @since documents it');
		continue;
	}
	if (array_filter($documented, static fn (array $doc): bool => $doc['deprecated'])) {
		$omit('its docblock says @deprecated');
		continue;
	}
	if (array_filter($documented, static fn (array $doc): bool => $doc['private'])) {
		$omit('its docblock says @access private');
		continue;
	}
	$canonical = $documented[0];
	$counts = array_column($sites, 'count');
	$passed = in_array(null, $counts, true) ? 0 : min($counts);
	// Each docblock that documents the hook must give the same type at a position.
	$agreed = count($canonical['params']);
	foreach ($documented as $doc) {
		$agreed = min($agreed, count($doc['params']));
		for ($position = 0; $position < $agreed; $position++) {
			if ($doc['params'][$position]['type'] !== $canonical['params'][$position]['type']) {
				$agreed = $position;
			}
		}
	}
	$arguments = array();
	// Why the contract stops: the text for the field, and the reason a filter
	// gets no contract when it stops at the filtered value.
	$stop = null;
	$filterReason = $canonical['params'] === array() ? 'its docblock documents no filtered value' : null;
	$refusal = null;
	$seen = array();
	foreach ($canonical['params'] as $position => $param) {
		$label = left_out($canonical['params'], $position);
		if ($position >= $passed) {
			$stop = in_array(null, $counts, true)
				? "{$label} A WordPress 7.0 caller passes the arguments as a spread or an array variable, so their number is not known."
				: "{$label} A WordPress 7.0 caller passes only " . ($passed === 1 ? '1 argument.' : "{$passed} arguments.");
			$filterReason = 'a WordPress 7.0 caller passes no countable filtered value';
			break;
		}
		if ($position >= $agreed) {
			$stop = "{$label} Two docblocks of this hook document different arguments from there.";
			$filterReason = 'two docblocks disagree on the filtered value';
			break;
		}
		$haxe = $param['variadic'] ? null : (SCALAR_TYPES[$param['type']] ?? null);
		if ($param['type'] === POST_TYPE && !$param['variadic'] && ($kind === 'action' || $position > 0)) {
			$haxe = 'HookPost';
		}
		if ($haxe === null) {
			$stop = "{$label} A callback takes only String, Int, Bool and HookPost arguments in this profile.";
			$filterReason = $param['variadic'] ? 'the filtered value is variadic' : 'the filtered value is documented as ' . type_group($param['type']);
			if ($position === 0 && !$param['variadic'] && never_matches($param['type'])) {
				$refusal = "WordPress 7.0 documents its filtered value as `{$param['type']}`, which is never a `String`, `Int` or `Bool`";
			}
			break;
		}
		$argument = $param['name'] === null ? null : argument_name($param['name']);
		if ($argument === null || isset($seen[$argument])) {
			$stop = "{$label} The docblock does not name each argument once.";
			$filterReason = 'the docblock does not name the filtered value';
			break;
		}
		$seen[$argument] = true;
		$arguments[] = array($argument, $haxe);
	}
	$override = $overrides['narrow'][$name] ?? null;
	if ($override !== null) {
		if ($override['keep'] >= count($arguments)) {
			fail("override for {$name} keeps {$override['keep']} arguments, but the docblock contract has only " . count($arguments) . '; remove the entry');
		}
		$usedOverrides[$name] = true;
		$arguments = array_slice($arguments, 0, $override['keep']);
		$stop = left_out($canonical['params'], $override['keep']) . ' Narrowed by scripts/wordpress-hooks/overrides.json: ' . $override['reason'];
	}
	if ($kind === 'filter' && $arguments === array()) {
		$omit($override !== null ? 'scripts/wordpress-hooks/overrides.json removes the filtered value' : (string) $filterReason);
		// A value that is never a String, Int or Bool leaves nothing to declare.
		// A plugin may declare the others with its own contract.
		if ($override !== null) {
			$overriddenFilters[$name] = $override['reason'];
		} elseif ($refusal !== null) {
			$refusedFilters[$name] = $refusal;
		}
		continue;
	}
	if (isset($overrides['omit'][$name])) {
		$usedOverrides[$name] = true;
		$omit('scripts/wordpress-hooks/overrides.json: ' . $overrides['omit'][$name]);
		continue;
	}
	$state = $stop === null ? 'full' : ($arguments === array() ? 'no typed argument' : 'partial');
	$tally["{$kind} contract, {$state}"] = ($tally["{$kind} contract, {$state}"] ?? 0) + 1;
	$fields[camel_case($name)] = array(
		'alias' => false,
		'name' => $name,
		'kind' => $kind,
		'arguments' => $arguments,
		'stop' => $stop,
		'doc' => $canonical,
	);
}
foreach (array_merge(array_keys($overrides['omit']), array_keys($overrides['narrow'])) as $name) {
	if (!isset($usedOverrides[$name])) {
		fail("override for {$name} does not remove or narrow a generated contract; remove the entry");
	}
}
foreach (array_keys($fields) as $field) {
	if (in_array($field, HAXE_KEYWORDS, true)) {
		fail("field name {$field} is a Haxe keyword");
	}
}
// Two hook names may differ only by underscores, as admin_menu and adminmenu
// do; their fields then differ by case, which Haxe keeps apart. One field
// for two hooks fails.
$fieldOwners = array();
foreach ($calls as $call) {
	if ($call['name'] !== null && preg_match('/^[a-z0-9_]+$/', $call['name']) === 1) {
		$field = camel_case($call['name']);
		if (isset($fieldOwners[$field]) && $fieldOwners[$field] !== $call['name']) {
			fail("{$fieldOwners[$field]} and {$call['name']} give one Haxe field name, {$field}");
		}
		$fieldOwners[$field] = $call['name'];
	}
}

function wrapped(string $text, string $indent): string
{
	return $indent . str_replace("\n", "\n{$indent}", wordwrap($text, 100 - strlen($indent), "\n", false));
}

function signature(array $field): string
{
	$site = $field['doc']['site'];
	$parts = array("'{$field['name']}'");
	foreach ($field['doc']['params'] as $param) {
		$parts[] = trim(($param['type'] === '' ? '' : $param['type'] . ' ') . ($param['variadic'] ? '...' : '') . '$' . ($param['name'] ?? '?'));
	}
	return "`{$site['function']}( " . implode(', ', $parts) . " )` in `{$site['file']}`, line {$site['line']}.";
}

$out = array();
$out[] = '// Generated by scripts/wordpress-hooks/generate.sh from the WordPress 7.0';
$out[] = '// release (profiles/wp70-release/source.lock.json) and';
$out[] = '// scripts/wordpress-hooks/overrides.json. Do not edit: change the override';
$out[] = '// list or the generator and run generate.sh again.';
$out[] = '//';
$out[] = '// The descriptions of the hooks below come from WordPress: Copyright 2011-2026';
$out[] = '// by the contributors, GPL-2.0-or-later (LICENSES/THIRD_PARTY_NOTICES.md).';
$out[] = '//';
$out[] = '// CoreHooks is an abstract with static fields only, not a class: Haxe 4.3.7';
$out[] = '// puts the whole class that owns a field, with every field and its';
$out[] = '// documentation, into each completion item that it details. For the fields';
$out[] = '// below that is about 2 MB per item, and gigabytes for the list after';
$out[] = '// `CoreHooks.`. The items of an abstract carry no field list; the answer';
$out[] = '// still describes the fields once.';
$out[] = 'package wordpresshx;';
$out[] = '';
$out[] = 'import wordpresshx.WordPress;';
$out[] = 'import wordpresshx.api.HookPost;';
$out[] = '';
$out[] = '/**';
$out[] = "\tTyped contracts for WordPress 7.0 core actions and filters. They come from";
$out[] = "\tthe docblocks in the WordPress 7.0 source, narrowed by";
$out[] = "\tscripts/wordpress-hooks/overrides.json wherever the source or a type";
$out[] = "\trecorder run in WordPress 7.0 (scripts/wordpress-hooks/type-recorder.php)";
$out[] = "\tshows core passing another type. Register a callback as on any hook:";
$out[] = "\t`Hook.filter(CoreHooks.theContent, Site.addFooter)`.";
$out[] = '';
$out[] = "\tA contract lists the documented arguments that every core caller passes,";
$out[] = "\tup to the first one whose documented type is not exactly `string`, `int`,";
$out[] = "\t`bool` or `WP_Post`, which a callback takes as a `HookPost`. So a contract";
$out[] = "\tmay stop early, and an action may take no argument.";
$out[] = "\tA filter whose filtered value has another type has no contract here; one";
$out[] = "\twhose value is an array, an object or a callable cannot be declared";
$out[] = "\teither. Each field's documentation names the call, its source line, and";
$out[] = "\tthe arguments left out.";
$out[] = '';
$out[] = "\tA contract is checked at compile time against your callback, not against";
$out[] = "\tevery caller: the recorder checks about half of the typed contracts on one";
$out[] = "\tsingle-site install, the rest are unverified, and themes and plugins fire";
$out[] = "\tcore hooks too. When a call passes another type, the generated adapter";
$out[] = "\tskips your callback, returns a filter's value unchanged, and reports the";
$out[] = "\tcall with `_doing_it_wrong()`. Declare the hook yourself to replace the";
$out[] = "\tcontract: `Hook.declareAction` and `Hook.declareFilter` accept a covered";
$out[] = "\thook with a warning that names the contract they replace.";
$out[] = '';
$out[] = "\t`init`, `the_title`, `rest_api_init`, `admin_menu` and `admin_init` were";
$out[] = "\treviewed by hand against every caller. Their fields here are the reviewed";
$out[] = "\tcontracts of `Hooks`.";
$out[] = '**/';
$out[] = 'abstract CoreHooks(Void) {';
foreach ($fields as $field => $hook) {
	if ($hook['alias']) {
		$out[] = "\t/** `{$hook['name']}`: the contract reviewed by hand, `Hooks.{$field}`. **/";
		$out[] = "\tpublic static final {$field} = Hooks.{$field};";
		$out[] = '';
		continue;
	}
	$out[] = "\t/**";
	if ($hook['doc']['summary'] !== '') {
		$out[] = wrapped($hook['doc']['summary'], "\t\t");
		$out[] = '';
	}
	$out[] = wrapped(signature($hook), "\t\t");
	if ($hook['stop'] !== null) {
		$out[] = wrapped($hook['stop'], "\t\t");
	}
	$out[] = "\t**/";
	$parameters = implode(', ', array_map(static fn (array $argument): string => "{$argument[0]}:{$argument[1]}", $hook['arguments']));
	if ($hook['kind'] === 'filter') {
		$type = "FilterHook<({$parameters}) -> {$hook['arguments'][0][1]}>";
		$constructor = 'FilterHook';
	} else {
		$type = "ActionHook<({$parameters}) -> Void>";
		$constructor = 'ActionHook';
	}
	$out[] = "\tpublic static final {$field}:{$type} = new {$constructor}(\"{$hook['name']}\");";
	$out[] = '';
}
$quoted = static fn (string $text): string => str_replace(array('\\', '"'), array('\\\\', '\\"'), $text);
$out[] = "\t/**";
$out[] = "\t\tWordPress 7.0 filters that cannot be declared, each with the reason: the";
$out[] = "\t\tdocblock types their filtered value as an array, an object or a callable,";
$out[] = "\t\twhich is never a String, Int or Bool. `Hook.declareAction` and";
$out[] = "\t\t`Hook.declareFilter` refuse them.";
$out[] = "\t**/";
$out[] = "\t@:noCompletion static final refusedFilters:Array<String> = [";
foreach ($refusedFilters as $name => $reason) {
	$out[] = "\t\t\"{$name}: " . $quoted($reason) . '",';
}
$out[] = "\t];";
$out[] = '';
$out[] = "\t/**";
$out[] = "\t\tWordPress 7.0 filters whose contract the override list removes, each with";
$out[] = "\t\tthe override's reason. `Hook.declareFilter` accepts them and warns with";
$out[] = "\t\tthe reason; `Hook.declareAction` refuses them.";
$out[] = "\t**/";
$out[] = "\t@:noCompletion static final overriddenFilters:Array<String> = [";
foreach ($overriddenFilters as $name => $reason) {
	$out[] = "\t\t\"{$name}: " . $quoted($reason) . '",';
}
$out[] = "\t];";
$out[] = '';
foreach (array('filter' => 'filtersWithoutContract', 'action' => 'actionsWithoutContract') as $kind => $list) {
	$out[] = "\t/**";
	$out[] = "\t\tThe other WordPress 7.0 {$kind}s without a contract here, grouped by the";
	$out[] = "\t\treason. They can be declared, as {$kind}s only: `Hook.declare" . ucfirst($kind === 'filter' ? 'action' : 'filter') . '` refuses them.';
	$out[] = "\t**/";
	$out[] = "\t@:noCompletion static final {$list}:Array<String> = [";
	$groups = $withoutContract[$kind];
	ksort($groups, SORT_STRING);
	foreach ($groups as $reason => $names) {
		$names = array_values(array_filter($names, static fn (string $name): bool => !isset($refusedFilters[$name]) && !isset($overriddenFilters[$name])));
		if ($names === array()) {
			continue;
		}
		$out[] = "\t\t// {$reason}:";
		foreach ($names as $name) {
			$out[] = "\t\t\"{$name}\",";
		}
	}
	$out[] = "\t];";
	$out[] = '';
}
$out[] = "\t/**";
$out[] = "\t\tThe names that WordPress 7.0 builds when it fires a hook, with `*` for each";
$out[] = "\t\tpart that it fills in. A plugin cannot fire them (`WPHX7125`). Names that";
$out[] = "\t\tstart with such a part, such as `*_template`, are not listed.";
$out[] = "\t**/";
$out[] = "\t@:noCompletion static final dynamicHooks:Array<String> = [";
foreach (array_keys($dynamicHooks) as $pattern) {
	$out[] = "\t\t\"{$pattern}\",";
}
$out[] = "\t];";
$out[] = '';
$out[] = "\t/**";
$out[] = "\t\tThe WordPress 7.0 hooks whose names have a character outside a-z, 0-9 and _.";
$out[] = "\t\tThey have no contract here, and a plugin cannot declare them (`WPHX7108`,";
$out[] = "\t\tor `WPHX7129` for a capital letter).";
$out[] = "\t**/";
$out[] = "\t@:noCompletion static final separatedHooks:Array<String> = [";
foreach ($outsideAlphabet as $name) {
	$out[] = "\t\t\"{$name}\",";
}
$out[] = "\t];";
$out[] = '}';
$source = implode("\n", $out) . "\n";

foreach (explode("\n", $source) as $number => $line) {
	if (preg_match(GUARDED_WORDS, $line) === 1) {
		fail('generated line ' . ($number + 1) . " has a word that the weak-type guard rejects: {$line}");
	}
}
echo $source;

ksort($tally, SORT_STRING);
fwrite(STDERR, 'hook calls: ' . count($calls) . ", calls with a dynamic name: {$dynamic}, literal hook names: " . count($byName) . "\n");
foreach ($tally as $label => $count) {
	fwrite(STDERR, "  {$label}: {$count}\n");
}
